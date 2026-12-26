# Research: TypeScript output for clients, and a Haxe port of WordPress

Date: 2026-12-03. Tracker: `wordpresshx-khj.2` (P4 research epic). Status: research only; nothing here is scheduled, and none of it may displace the production goal (`wordpresshx-khj`, `wordpresshx-khj.1`).

> **Later report, 2026-12-26.** [A complete port of WordPress, and Playground](wordpress-port-and-playground.md) continues part B. The conclusion holds. Section 4 there corrects four points: that a second port attempt would meet the same wall, the first experiment (a block parser that is also compiled to Rust and Go), the reason of a preview without PHP on WebAssembly, and that functions such as `wpautop` are no candidates.

How to read this report: **[verified]** means I read the repository file or the cited source, or ran the count myself. **[inferred]** means it is my judgment from those facts. **[unverified]** means I could not confirm it and say so.

## 1. Executive summary

**Question 1: a TypeScript edition of WordPressHx for clients.**

- Worth doing, but as a *by-product of each plugin build*, not as a second product. The useful thing is a small npm package per plugin, emitted by genes-ts from the same Haxe declarations: a typed client for the plugin's REST routes, plus the TypeScript types of its block attributes and settings. A TypeScript or Next.js developer imports it and gets a compile error when the plugin's contract changes.
- This is nearly the same work as the typed browser client WordPressHx already plans for its own Haxe editor code (`wordpresshx-sdk-054`). Build that client in Haxe, compile it with the genes-ts library profile, and the TypeScript package costs little extra. [inferred]
- genes-ts can already do the generic part: strict `.ts`/`.tsx` or ESM `.js` plus `.d.ts`, a retained public library surface, literal-union enums, `Promise<T>`, React/HXX. [verified in `../genes/docs`]
- **Not worth it: a TypeScript authoring SDK** ("write Gutenberg blocks in TypeScript with WordPressHx's checks"). The checks are Haxe compile-time macros. genes-ts emits the *result* of a Haxe compile; it cannot hand a macro to a TypeScript author. Rebuilding the checks as TypeScript type gymnastics or a bundler plugin would be a second product, competing with `@wordpress/scripts` and `@wordpress/create-block` on their home ground. [inferred from verified code structure]
- First slice: Recipe Cards' build also writes a `recipe-cards-client` package; a hand-written strict TypeScript consumer compiles against it, fails to compile when a Haxe field is renamed, and gets the right answer from a real WordPress 7.0. It depends on the Genes upgrade (`wordpresshx-sdk-plan.7.1`).

**Question 2: a full port of WordPress through Haxe.**

- **A full port is not worth starting, and should not be an evolution of WordPressHx.** WordPress core is about 600,000 lines of PHP in 1,270 files, with about 4,000 global functions, 3,400 hook call sites and 1,100 `global` statements [verified by count on WordPress 7.0.0]. Its value is the plugin and theme ecosystem, which runs only on PHP semantics. A port that cannot run those plugins is a new CMS; a port that can run them still needs PHP.
- This project already tried. `../wordpresshx-port` ran for four weeks (591 commits, 2026-06-19 to 2026-07-16), produced about 15,000 lines of Haxe against that 600,000-line target, concluded that PHP must stay "the privileged compatibility host", and has been dormant since WordPressHx (the SDK) was split from it. [verified] Its own ADR-004 is the most relevant prior art there is.
- Everything outside this project points the same way: every "WordPress on another runtime" that worked did so by running real PHP somewhere else (Playground on WebAssembly, FrankenPHP in Go, PeachPie on .NET), and the rewrites in other languages kept none of the ecosystem. Section 3.3 gives the sources.
- **What is worth keeping alive is narrower and cheaper: make *WordPressHx plugins* portable, not WordPress.** A plugin written against WordPressHx's plan types and its PHP-free `wordpresshx.api` depends on a small, typed, enumerable slice of WordPress. That slice could one day be served by another host. The roughly 77,000 existing PHP plugins cannot move; plugins authored in WordPressHx could. [inferred]
- So: keep the WordPress semantic model backend-neutral inside WordPressHx (already under way), run two small experiments when the production goal allows, and decide at a checkpoint. If a second runtime ever becomes real, it is a **separate project** that consumes WordPressHx's versioned packages.

## 2. Part A: TypeScript output via genes-ts

### 2.1 Where things stand [verified]

- The browser half compiles Haxe with genes-ts to TSX, which `@wordpress/scripts` bundles (`docs/why-wordpresshx.md:277`). The pin is genes-ts 1.41.4 (`packages/gutenberg/haxe_libraries/genes-ts.hxml:1`); Genes `main` is v2.3.6, 225 commits later. The upgrade is `wordpresshx-sdk-plan.7.1`, and `wordpresshx-sdk-plan.7.6` replaces the local React type copies with `genes.react`.
- WordPressHx already uses the genes-ts library profile: `packages/gutenberg/README.md` records "an SDK-owned Haxe export directive projected to the generic `@:genes.library` retention contract" and "an ordinary JavaScript caller of both bundled outputs". So "Haxe compiled to a library that non-Haxe code imports" is a proven path here, on one fixture.
- A REST route's response is typed on the server, and the plan records it: `PluginRoute` has `namespace`, `path`, `permission`, and a handler with typed `parameters` and `response` fields (`packages/cli/project-api/wordpresshx/plan/PluginPlan.hx:112-139`). No client is generated: "WordPressHx does not generate a typed browser client for it. That is planned (`wordpresshx-sdk-054`)" (`docs/why-wordpresshx.md:267`).
- Limits of today's routes: `GET` only, path parameters of `Int` or `String`, a flat record response of `String`/`Int`/`Bool` (`PluginPlan.hx:111`, `:133-136`). Arrays of records are `wordpresshx-khj.1.23`.
- 24 of the 63 Haxe files under `packages/gutenberg/src` use macros (count by `grep`). The block, data-store and HXX checks live in those macros (`block/_internal/*Builder.hx`, `hxx/_internal/BrowserHxxLowerer.hx`).

### 2.2 What genes-ts emits today [verified in `../genes`]

| Capability | State | Source |
| --- | --- | --- |
| Strict split-ESM TypeScript source (`.ts`/`.tsx`), `-D genes.ts` | "Bounded-ready" for the checked fixtures | `../genes/docs/OUTPUT_MODES.md:24` |
| Classic ESM `.js` with `.d.ts` (`-D dts`), no `tsc` step | Runtime is the more mature path; `.d.ts` is "bounded and improving", complex package shapes are separate work | `OUTPUT_MODES.md:25-26` |
| Reusable-library profile: `@:genes.library` + `-D genes.library` keeps a class's whole public surface through DCE and adds a root ESM re-export | "Bounded-ready for explicitly marked classes", checked on TypeScript 5/6/7 | `OUTPUT_MODES.md:27`, `:124-160` |
| Plain exported functions and constants (`@:genes.moduleFunction`, `@:genes.moduleValue`, with `@:expose`) | Documented, both profiles | `../genes/README.md` feature list; `docs/MODULE_FUNCTIONS.md` |
| `typedef` records to `export type`, `enum abstract` to literal unions, `Null<T>` to `T \| null`, `js.lib.Promise<T>` to `Promise<T>` | Documented typing policy | `docs/typescript-target/TYPING_POLICY.md:18`, `:202`, `:227-256` |
| React/HXX to typed TSX, JSX, or `createElement` | Documented; one semantic plan, four output shapes | `docs/typescript-target/REACT_HXX.md:1-12` |
| npm packaging | Documented templates (`package.json` `exports`, `tsconfig`), not generated by Genes | `docs/PACKAGING.md` |
| Minimal runtime (`-D genes.ts.minimal_runtime`): no reflection registries | Documented | `docs/typescript-target/MINIMAL_RUNTIME.md` |

Genes describes itself as "production-capable for controlled, tested project profiles" and warns that passing `tsc` "does not by itself prove that every exported type is complete or precise" (`../genes/README.md`, `OUTPUT_MODES.md:29-31`). So each shape WordPressHx publishes needs its own consumer test.

### 2.3 What "for clients" could mean

| Option | What the TS developer gets | Value | Effort | Verdict |
| --- | --- | --- | --- | --- |
| **1. Typed REST client per plugin** | `import {convert} from "recipe-cards-client"`; `convert(250)` returns `Promise<Conversion>`; a renamed field is a TS compile error | **High.** This is the drift WordPressHx exists to remove ("Two languages share no types", `docs/why-wordpresshx.md` section 1), extended to the plugin's outside consumers | **Low to medium**, because `sdk-054` needs the Haxe client anyway and the plan already carries every fact | **Do first** |
| **2. TS types for block attributes and settings** | `CardAttributes`, option names and types, block names as literal types | **Medium.** Useful to a hand-written view script, a headless renderer that reads parsed blocks, or a mixed Haxe/TS team | **Low**: falls out of the same package once option 1 exists | **Ship with option 1** |
| **3. TS library of the block/editor SDK** | TS authors register blocks through WordPressHx and get its checks | **Low.** The checks are macros and do not cross (below). What does cross (typed prop interfaces for a dozen components) duplicates the types Gutenberg already ships | **High**, and permanent: a second authoring surface to document, test and keep in step | **Do not build** |
| **4. Headless front ends** (Next.js and similar) | A typed way to read a WordPressHx plugin's routes, and later core content, from a separate front end | **Medium to high** for the owner's planned reference sites (`wordpresshx-sdk-113` to `-116`) | **Low** once option 1 exists: a TS Next.js app imports the npm package; a NextJsHx app imports the Haxe client directly and needs no TypeScript | **Covered by option 1**; core content types are a later, separate question |

Why option 3 does not work the way it sounds. WordPressHx's checks run *while Haxe compiles*: `WordPress.plugin` and `StaticBlock.register` are macros that read declarations and report positioned errors. genes-ts runs after typing and prints the typed program as TypeScript. A TypeScript author who imports that output gets functions and types, not the macro. To give them "a render function that disagrees with the attributes does not compile", someone must re-express each check either in TypeScript's type system (possible for a few, awkward for most) or as a bundler/`tsc` plugin (a new compiler front end). Neither comes from genes-ts. The honest pitch to a TypeScript-only team is option 1 and 2: *consume* a WordPressHx plugin with types; to *author* with the checks, write Haxe. [inferred from the verified structure in 2.1]

One sub-case of option 3 is reasonable and already planned in spirit: mixed projects where a Haxe block uses a hand-written TSX component, or the reverse. Genes documents both directions (`docs/typescript-target/INTEROP.md`), and NextJsHx has a worked gradual-adoption example (`../nextjshx/docs/mixed-language-adoption.md`). That is interop, not an edition, and needs no new product.

What TypeScript developers already have, so this report does not oversell options 1 and 2 [sources in section 6]:

- Gutenberg is converting its own packages to TypeScript (tracking issue #67691, open since December 2024; block-editor, core-data and components are done, `editor` and the packages behind it are not).
- `wp-types` gives hand-written types for core's REST entities (`WP_Post`, `WP_User` and so on), "not automatically generated from WordPress core, but tested against core's output".
- `block.json` has an official JSON schema.
- The WP OpenAPI plugin publishes an OpenAPI 3.1 document from a running site's registered routes. It has about 400 installs and is tested only to WordPress 6.8. It can describe a plugin's routes only as well as the plugin's hand-written `args` and `schema` arrays do.

So core's own entities are covered, and nothing found derives a typed client for a *plugin's custom routes* from the plugin's source. That gap is what option 1 fills.

### 2.4 Design sketch for option 1 [inferred]

There are two ways to produce the package. Both start from the plan.

- **(a) Plan to generated Haxe client to genes-ts.** `wphx build` writes a small Haxe module from the plan: one function per route, the response record as a `typedef`, a `Transport` interface. genes-ts compiles it with the library profile. Haxe editor code in the same plugin imports the Haxe module; outsiders import the emitted package.
- **(b) Plan to `.d.ts` and `.js` text directly.** A hundred lines of emitter, no Genes involved.

By the repository's "Smallest Effective Design" rule, (b) is the baseline to beat. I still recommend (a), for three reasons: `sdk-054` requires a client that *Haxe* browser code can call, so the Haxe module must exist anyway; one generator then serves both audiences and they cannot drift; and type printing (nullability, enums, records, later arrays and unions) is exactly what genes-ts already tests on three TypeScript versions. If the Genes upgrade is still far off when this starts, (b) is an acceptable stopgap for *types only*, and should be deleted when (a) lands.

Shape of the output for Recipe Cards (illustrative, not generated):

```ts
export type Conversion = { grams: number; ounces: number };
export type RestError = { code: string; message: string; status: number };
export type Transport = (request: { method: "GET"; path: string }) => Promise<unknown>;
export declare function createClient(transport: Transport): {
  convert(grams: number): Promise<Conversion>;      // GET /recipe-cards/v1/convert/<grams>
  kitchen(): Promise<KitchenStatus>;                // requires edit_posts
};
```

Decisions the slice must make:

- **Transport is injected.** Inside wp-admin the right transport is `@wordpress/api-fetch` (it adds the nonce and the REST root). A headless site uses `fetch` with a base URL and, for capability routes, an application password or its own session. The client must not pick one.
- **Decode or trust?** A REST answer is untrusted input to the client. A generated decoder that checks the record's fields costs little and makes the `Promise<Conversion>` type true at run time; NextJsHx made the same choice for its request boundary (`../nextjshx/docs/codecs.md`). Recommended: decode by default.
- **Errors.** WordPress answers failures as `{code, message, data: {status}}`. The client should return or throw one typed error shape.
- **Haxe `Int` is 32-bit; TypeScript `number` is not.** The server already rejects out-of-range values with a 400 (README, "adapters that check each argument's PHP type"). The TS type stays `number`; say so in the generated doc comment.
- **Versioning.** The package version is the plugin version from the plan. The package is a build output, like the ZIP.

### 2.5 What genes-ts must provide, and where each gap belongs

Generic gaps (to **Genes**, as reduced, WordPress-free fixtures, per `AGENTS.md` "Genes and Downstream Ownership"):

1. **Doc comments in emitted `.ts`/`.d.ts`.** A client package is read through editor hover. I found no statement in the Genes docs that Haxe doc comments are carried to JSDoc. [unverified: check in the slice; file a Genes task only if missing]
2. **Library output that is small.** A client of two functions should not ship the Haxe runtime's reflection tables. `minimal_runtime` plus module functions should give near-handwritten output; the slice should measure the byte size and treat a surprise as a Genes issue.
3. **Declaration precision for the published shape.** Genes marks classic `.d.ts` as "bounded and improving". The slice should use the TS-source profile plus `tsc` to make `.d.ts` (Genes' own "Mode A", `docs/PACKAGING.md`), and add negative consumer tests (`@ts-expect-error`), which is Genes' own recommended evidence.
4. **Generic record decoders from a `typedef`**, if WordPressHx and NextJsHx both end up generating them. NextJsHx has `nextjs.codec.*`; a framework-neutral decoder core would belong in Genes. Decide only after the second consumer exists. [inferred]

WordPress-specific parts (stay in **WordPressHx**): the route-to-function generator; URL building for REST roots and plain-permalink sites (`?rest_route=`); nonce and application-password transports; the `WP_Error` shape; writing `package.json`; mapping block attributes and settings to exported types; the WordPress 7.0 runtime test.

Not a gap: packaging. Genes documents the `package.json` and `tsconfig` templates; `wphx` writes them.

### 2.6 Fit with the current plan

- **Order.** After `wordpresshx-sdk-plan.7.1` (Genes v2.3.x from one pin source). Doing it on 1.41.4 means doing it twice. `wordpresshx-khj.1.7` (route templates, one namespace per plugin) and `wordpresshx-khj.1.23` (arrays of records) change the route shape, so the slice should either follow them or stay on today's flat `GET` routes and accept a regeneration later.
- **Plan types.** The client generator reads only `PluginPlan`; it needs no PHP option. That is a second consumer of the backend-neutral plan, which is modest evidence that the refactor in PR #59 was the right cut.
- **PR #62 (`wordpresshx.api`).** Not needed for the client. It matters for Part B.
- **NextJsHx.** `wordpresshx-sdk-113` ("reusable WordPress content and NextJsHx adapter surface") is the existing home for headless work. The client package is its smallest input.

### 2.7 Recommendation and first slice

**Recommendation.** Treat "TypeScript edition" as *typed TypeScript outputs of a WordPressHx plugin*. Build the REST client once in Haxe (it is `sdk-054`'s browser client), emit it with genes-ts as a per-plugin npm package, and put block-attribute and settings types in the same package. Do not build a TypeScript authoring SDK.

**First slice.** `wphx build` for Recipe Cards also writes `dist/recipe-cards-client/` (`package.json`, `index.js`, `index.d.ts`).

**Acceptance check** (each expected value written by hand):

1. A hand-written consumer, compiled with `tsc --strict`, calls both routes and reads `ounces`. It compiles.
2. Negative cases marked `@ts-expect-error` fail as expected: `convert("250")`, reading `conversion.ounce`, calling a route that does not exist.
3. Drift: a fixture copy of the plugin renames `ounces` in Haxe; the unchanged consumer no longer compiles.
4. Runtime: in the existing first-vertical WordPress 7.0 lane, a Node script imports the package with a `fetch` transport and gets `{grams: 250, ounces: 9}`; the capability route yields the typed error for a visitor.
5. Two builds are byte-identical, and the Haxe editor code of a fixture plugin calls the same client.

## 3. Part B: a Haxe port of WordPress

### 3.1 Scale and shape of WordPress core

Counts on WordPress 7.0.0 (`wordpress-develop` at `26b68024`, `src/` without `wp-content`), by `find`/`grep` [verified; these are rough lexical counts and include bundled libraries such as SimplePie and sodium_compat]:

| Measure | Count |
| --- | --- |
| PHP files | 1,270 (1,012 in `wp-includes`, 243 in `wp-admin`) |
| PHP lines | about 600,900 |
| Global function declarations | about 4,020 |
| Class declarations | about 700 |
| `do_action`/`apply_filters` call sites | about 3,430 |
| `global $...` statements | about 1,120 |
| `$wpdb->` uses | about 1,980 |
| PHPUnit test files upstream | 1,088 |

The browser side is as large again: the port's inventory counted 17,732 executable source units across WordPress 7.0 and two Gutenberg baselines, of which 8,263 are JavaScript and 5,259 TypeScript/TSX (`../wordpresshx-port/manifests/inventory-summary.v1.json`). [verified]

From outside sources [read by a research sub-agent on 2026-12-03; each link is in section 6]: WordPress runs 38.2% of all websites and 57.2% of those with a known CMS (W3Techs). The wordpress.org directory reports 77,458 plugins and 8,876 themes. GitHub's language statistics for `wordpress-develop` give about 42 MB of PHP and 6 MB of JavaScript. WordPress's own training material says core has "more than 3000 available hooks", which agrees with the count above. The current release line appears to be 7.1; the counts above are for 7.0.0, the version WordPressHx tests. [unverified: an independent published line count; OpenHub refused the request]

The shape matters more than the size. WordPress behavior that is "inseparable from PHP execution semantics", as this project's own earlier analysis lists it: "references, globals, dynamic properties, conditional declarations, include/caller scope, output buffers, hooks, callbacks, reflection, backtraces, diagnostics, PHP resources, serialization, object identity, load order, and original file paths" (`../wordpresshx-port/docs/adr/ADR-004-haxe-semantic-authority-and-native-provider-policy.md`, Context). [verified quote]

Four examples of that shape, each from WordPress's own reference:

- **Hook dispatch is stateful and re-entrant.** `WP_Hook` keeps callbacks by priority and tracks `$iterations`, `$current_priority` and `$nesting_level` so that a hook can fire inside itself, and `resort_active_iterations()` repairs a run in progress when a callback is added or removed during it. An `all` hook sees every call.
- **PHP's `serialize()` format is in the database.** `get_option()`, `get_metadata_raw()` and others pass stored values through `maybe_unserialize()`. Any runtime that reads real WordPress data must read and write that format, including serialized PHP objects that plugins stored.
- **Functions can be replaced wholesale.** `wp-includes/pluggable.php` holds functions (`wp_hash_password`, `wp_check_password`, `get_avatar` and more) that a plugin may define first. Drop-ins such as `db.php` and `object-cache.php` replace whole subsystems. [the drop-in mechanism is common knowledge; not re-read for this report]
- **`$wpdb` speaks MySQL.** The official SQLite Database Integration plugin shows what leaving MySQL costs: a `wpdb` drop-in with a pure-PHP MySQL lexer, parser and AST translation layer. It is still a "feature plugin" with about 6,000 installs.

### 3.2 The hard part: the ecosystem

WordPress's reach (38.2% of websites) rests on about 77,000 directory plugins and 8,900 themes, plus the commercial ones outside the directory. Matt Mullenweg's answer to Cloudflare's EmDash in April 2026 states the position plainly: "the fact that plugins can change every aspect of your WordPress experience is a feature, not a bug!"

A plugin is not a client of an API; it is PHP code loaded into the same process with `include`, sharing globals, calling any of about 4,000 functions, and hooked into about 3,400 call sites, any of which may pass references or expect a particular load order. So there are only three honest positions for a non-PHP WordPress:

1. **Run real PHP anyway** (embedded or compiled). Then the ecosystem works, and the port's code is the part that was not needed.
2. **Drop PHP plugins.** Then it is a new CMS that reads WordPress data. It competes with Ghost, Strapi, Payload and EmDash, not with WordPress.
3. **Support a declared subset**: plugins written against a typed, enumerable API. This is the only position where WordPressHx has something nobody else has. [inferred]

### 3.3 Prior art

**In this project: `wordpresshx-port`** [verified in `../wordpresshx-port`]. It set out to "port WordPress 7.0 and its distribution-aligned Gutenberg surface to Haxe while preserving the PHP-facing WordPress ecosystem contract" (README). Facts:

- 591 commits between 2026-06-19 and 2026-07-16; no commit since.
- 105 Haxe files, 15,233 lines under `src/`, the largest areas being `WP_Http` (42 files) and `wpdb` (24). Hooks are one 275-line file. That is about 2.5% of core's PHP line count, and much of it is adapter contract rather than owned behavior.
- Its progress matrix reports 46.4%, and says in the same paragraph that this "is an evidence-weighted program estimate, not source-line completion". Thirty points of the 46 come from governance and compiler foundations; "WordPress PHP runtime Haxe ownership" is scored 38% of its 40 points; browser ownership is 0 (`docs/operations/progress-matrix.md`).
- Its accepted architecture (ADR-004, 2026-06-22) is: Haxe-owned semantics, "generated PHP compatibility adapter as the privileged host", and other targets only for "narrowly eligible pure internal kernels", because "PHP and Rust are not symmetric adapters while PHP plugin compatibility is a requirement".
- ADR-004 also lists the eligibility test for moving anything off PHP (scalar or immutable inputs, no callbacks, no globals, no output, PHP fallback kept, differential equivalence) and the candidates: block parser and tokenizer, text diff, SQL and `dbDelta` lexing, schema validation, HTML tokenizer internals.

My reading [inferred]: four weeks of intense work bought a sound architecture decision and a large evidence apparatus, and very little owned WordPress behavior. `AGENTS.md`'s later rules against "committed receipts" and "parallel audit databases" read as the lesson. A second attempt would meet the same wall unless it changed the goal, not the effort.

**Real PHP on another host. This is the pattern that works.** [sources read 2026-12-03 unless marked]

- *WordPress Playground* recompiles PHP 7.0 to 8.4 to WebAssembly and runs unmodified WordPress in a browser or in Node, with SQLite. Documented limits: 5 to 10 seconds for a fresh load, 30 to 60 with WooCommerce, a 64 MB initial memory, and not every WP-CLI command. `wp-now` is deprecated in favour of `@wp-playground/cli`. Automattic's Studio app now describes itself as using a "bundled native PHP runtime and a SQLite database".
- *FrankenPHP* embeds the real PHP interpreter in a Go server and has been supported by the PHP Foundation since May 2025.
- *PeachPie* compiles PHP to .NET, and *WpDotNet* ships "All of WordPress as a .NET Standard assembly, without PHP". It is the only project found that runs WordPress plugins off the PHP interpreter, and it does so by implementing *PHP*, not by rewriting WordPress. PeachPie is "maintained in our spare time"; the WpDotNet package is labelled pre-release.

**Other PHP implementations. Mostly a record of retreat.**

- *HHVM* dropped PHP compatibility after v3.30 (2018); WordPress had already removed it from its test infrastructure in 2017.
- *KPHP* (VK) compiles a "limited subset of PHP" with no call-by-name and no mixed-type arrays, which excludes WordPress. *Uniter* (PHP to JavaScript) supports "only a small subset of PHP's standard library".
- *phprs*, a PHP interpreter in Rust, first claimed WordPress support and at v0.1.12 says the WordPress bootstrap is blocked. [from search snippets only]
- PHP-to-Go and PHP-to-Python transpilers found are small subset tools. No transpiler found has moved WordPress. [Quercus, JPHP and Phalanger were not checked]

**Rewrites and successors. They keep the data or the API, never the plugins.**

- *Cloudflare EmDash* (preview April 2026, 1.0 in September 2026) is TypeScript on Astro, calls itself a "spiritual successor to WordPress", and states that "no WordPress code was used". Migration is content only (WXR import or an exporter plugin). Its plugins are new code in sandboxed isolates with declared capabilities.
- *Pursae* (created 2026-10-31) is a "1:1 WordPress clone, rewritten in Go". It implements the `wp/v2` and `wc/v3` REST APIs, with gaps, on PostgreSQL with its own schema. PHP plugins and themes "never migrate"; its plugins are Go compiled to signed WebAssembly. No Multisite, XML-RPC or Site Editor.
- *Automattic's wordpress-rs* is a Rust *client* for the REST API with Kotlin and Swift bindings, and "shouldn't be considered production-ready yet". Automattic's own Rust effort sits on the client side of the REST boundary.
- *ClassicPress* is a PHP fork (WordPress 6.2 without Gutenberg), so it keeps the ecosystem by staying PHP. [search snippet]
- *Headless WordPress* (Faust.js, Next.js front ends, WPGraphQL) keeps PHP WordPress as the back end and replaces only the theme layer. [Faust.js status from a search snippet; the others not re-checked]

**What the prior art says** [inferred]:

1. The REST API and the content model are the portable surface. Pursae, EmDash's importer, wordpress-rs and every headless front end stand on it.
2. Nobody has moved the plugin ecosystem except by implementing PHP itself.
3. Both new systems (EmDash, Pursae) replaced "any PHP code in the process" with *declared, sandboxed plugin contracts*. A WordPressHx plugin plan is already such a declaration: its hooks, routes, options and capabilities are listed before the code runs. That is the one place where this project is ahead of a plain port.
4. Two block-grammar implementations from one specification already exist upstream (below), which is the model for a shared kernel.

### 3.4 Haxe target landscape

Stock Haxe targets: JavaScript, PHP, C++, HashLink, JVM, Python, Lua, Neko, and in Haxe 4 also C# and Java source. Stable Haxe is 4.3.7 (2025-05-09), the version every project here pins. The Haxe 5 preview (5.0.0-preview.1, 2025-07-04) removes the C# and Java targets and keeps JVM. So the stock server-side choices are PHP, JavaScript on Node, JVM, C++ and HashLink. All are mature as compilers; what each lacks for a WordPress-like server is libraries (MySQL drivers, HTTP servers), not language support. [inferred]

Reflaxe itself (the framework for custom targets) is at v3.0.0 in the sibling checkout, with a 4.0.0 beta upstream; its author's own targets (C++, C#, GDScript) each describe themselves as incomplete or in development.

Custom targets in the sibling checkouts [verified from each repository's README and Git log; "self-declared" is the project's own statement]:

| Target | Repository | Activity | Self-declared maturity |
| --- | --- | --- | --- |
| PHP (reflaxe.php) | `compiler/reflaxe.php` here | active | "Private 0.x workspace package"; a deliberately bounded admitted surface (scalars, one class shape, unary closures) |
| TypeScript/JS (genes-ts) | `../genes` | v2.3.6, active | "production-capable for controlled, tested project profiles" |
| Rust (reflaxe.rust) | `../haxe.rust` | v0.102.0, 977 commits, commit on 2026-12-03 | "pre-1.0. It is usable in production only on the paths that your own application tests" |
| Go (reflaxe.go) | `../haxe.go` | v0.54.3, 1,039 commits; local checkout last commit 2026-08-09, GitHub last push 2026-12-03 | "a pre-1.0 beta for pinned, application-qualified portable workloads" |
| Go (hx2go, third party) | `../hx2go` | local checkout last commit 2026-03-06, GitHub last push 2026-12-01 | "Work in progress" |
| Elixir (reflaxe.elixir) | `../haxe.elixir.codex` | v0.42.37, 3,017 commits, active | "Pre-1.0: suitable for controlled pilots inside documented, pinned paths" |
| Ruby (reflaxe.ruby) | `../haxe.ruby` | v1.26.5, active | "stable 1.x" badge |
| C (reflaxe.c) | `../haxe.c` | last commit 2026-10-28 | "M0 architecture scaffold" |
| OCaml (reflaxe.ocaml, hxhx) | `../haxe.ocaml` | v0.34.0, last commit 2026-09-13 | experimental lanes |

Judgment [inferred]: for a *pure* kernel (strings in, value tree out) the stock JS and PHP targets are safe today, and Rust or Go are plausible for an experiment. For a *server* (HTTP, MySQL, files, concurrency) on Rust or Go, each target's own README says to qualify every path yourself. None is a base on which to promise a WordPress runtime.

### 3.5 The realistic incremental path (a "strangler")

Ordered from cheap and useful now, to expensive and speculative. Steps 1 and 2 are already WordPressHx work and pay for themselves without any port.

1. **A backend-neutral WordPress semantic model.** Started: `PluginPlan` "names no PHP construct, so another emitter can read it"; the only target-specific value is the `php` options record (`PluginPlan.hx:8-11`, `:25`); the PHP emitter's rules are split into `PhpTargetRules.hx`. Remaining work is already tracked (`wordpresshx-khj.1.22`: PHP namespace out of the plan in v7).
2. **A typed API with more than one backend.** PR #62's `wordpresshx.api` has public modules that "name no PHP type" with the PHP backend in `wordpresshx.api._php` (PR description). `wordpresshx-khj.1.25` adds an in-memory backend so plugin code runs under `--interp`. That second backend is the real test of neutrality, and it is wanted anyway for fast plugin unit tests. **Every API added should pass through both.** This is the cheapest insurance for the port idea and costs nothing extra if kept as a rule.
3. **Pure subsystems shared across targets.** Candidates, by ADR-004's eligibility test:
   - *Block grammar: parse and serialize.* Gutenberg publishes a PEG specification (`block-serialization-spec-parser`) and a default parser package that "provides native PHP and JavaScript parsers that implement the specification". So upstream already keeps two hand-written implementations of one grammar in step, which is exactly the duplication a single Haxe source removes. It is the best first kernel: specified, pure, with upstream fixtures, and useful to WordPressHx itself (a headless renderer or a build-time check needs to read block markup without WordPress).
   - *REST schema validation and sanitizing* (the JSON-schema subset behind `rest_validate_value_from_schema`). Pure; needed by a typed client's decoder as well.
   - *Hook dispatch* as a small state machine (priorities, nested calls, removal during a run). Portable in itself, but only useful off PHP if callbacks are also off PHP, so it has value only on a non-PHP host.
   - *Not* candidates: `wpautop`, KSES, shortcodes, formatting. They are pure in principle but defined by PCRE behavior and twenty years of edge cases; parity would need fuzzing against PHP for little gain.
4. **A WordPress-compatible REST and data surface on another runtime** (the "plugin host" experiment). A small server in Haxe, compiled first to JavaScript on Node, that reads a plugin's `PluginPlan`, binds its handlers to an in-memory or SQL backend of `wordpresshx.api`, and serves `/wp-json/<namespace>/...` with the same status codes and bodies as WordPress for that plugin. This does not port WordPress. It ports *the contract a WordPressHx plugin relies on*. If it works on Node, compiling the same host to Rust or Go is then a compiler-maturity question with a concrete test.
5. **Reading real WordPress data from that host**: the 12-table schema, serialized option values, post meta. This is where cost climbs (PHP `serialize` format, `wp_options` autoload, object cache, capabilities and roles stored as serialized arrays) and where a rule is needed: read-only first.
6. **Where PHP must stay**, in every version of this path: third-party plugins and themes, classic PHP templates, wp-admin screens, anything that hooks core, drop-ins, WP-CLI packages, and core's own update and install machinery. A non-PHP host would sit *beside* a WordPress site (same database, read-mostly) or serve sites built only from WordPressHx plugins. It never replaces PHP WordPress for the general case.

### 3.6 Separate project, or an evolution of WordPressHx?

**Recommendation: a separate project if it ever becomes real; until then, no project at all, only two rules and two experiments inside WordPressHx.**

Reasons:

- **The promise would break.** WordPressHx's central claim is "WordPressHx does not replace, fork or patch WordPress" (README, first paragraph). A runtime that implements WordPress behavior is a different product with a different user, and the positioning rule in `AGENTS.md` ("extends ordinary WordPress and Gutenberg rather than replacing their runtimes") forbids blurring them.
- **The evidence standards differ.** WordPressHx proves things in real WordPress. A port proves things *against* real WordPress as an oracle. Mixing the two scorecards in one repository is what `wordpresshx-port` did, and its matrix shows the result.
- **The split already exists and was decided once.** ADR-019 of the port and the memory `sdk-full-port-alternative-positioning` define WordPressHx as the alternative to the full port, and say: "Do not import full-port internals or imply whole-Core Haxe ownership". Folding a port back in would reverse an owner decision without new evidence.
- **Dependency direction is clean one way only.** A host project can depend on WordPressHx's published plan types, rules and `wordpresshx.api` signatures. WordPressHx must never depend on the host. That is a package boundary, so it should be a repository boundary when the time comes.

What becomes the shared core, and stays in WordPressHx: `wordpresshx.plan` (types, codec, rules), `wordpresshx.api` public signatures, the hook contracts (`wordpresshx-khj.1.14`), and any pure kernel from step 3 that WordPressHx itself uses. Kernels with no WordPress-specific knowledge (a generic JSON-schema validator, for example) would go wherever their semantics put them, the same test `AGENTS.md` applies to Genes.

`../wordpresshx-port` should stay what the memory `wordpresshx-port-bounded-reuse` already says it is: a read-only source of evidence and design notes. Do not revive it.

### 3.7 Decision checkpoint

Do not start a port project unless all of these are true:

1. WordPressHx's production goal is met or clearly not blocked by this work (owner decision).
2. A real WordPressHx plugin exists that someone wants to run off PHP, with a named reason (edge hosting, a static build, a preview in the browser without PHP-on-WebAssembly, a shared service). Without a user, this is architecture for its own sake.
3. The two experiments below passed.
4. The `wordpresshx.api` surface is large enough that a useful plugin runs on it alone, and every function has two backends.

**First experiment (pure kernel, about a week).** A Haxe block parser and serializer, compiled to PHP and JavaScript, checked against Gutenberg's own fixture corpus and differentially against core's PHP parser. Then compile the same source with reflaxe.rust and reflaxe.go and record what breaks. Result: a reusable WordPressHx component, plus a hard measure of target maturity on real WordPress logic.

**Second experiment (plugin host, about two weeks, only after `wordpresshx-khj.1.25`).** Serve Recipe Cards' two routes from Node with the in-memory backend, and compare status, headers that matter, and body bytes with the WordPress 7.0 lane for a fixed list of requests. Result: a yes or no on "WordPressHx plugins are portable", and a list of the WordPress behaviors the plan does not yet describe.

If both pass and condition 2 holds, write an ADR and open the separate repository. If either fails, record why and close the question.

## 4. Risks and unknowns

- **Part A, drift of scope.** "TypeScript edition" invites a second authoring product. The guard is the acceptance check in 2.7: consumers only.
- **Part A, Genes gaps unknown until tried**: doc comments in output, output size, declaration precision for a generated client. Each is small; none is verified.
- **Part A, route model churn.** `khj.1.7` and `khj.1.23` will change what a route can return. A client built before them is regenerated, not redesigned, but the published type shapes will change.
- **Part A, false confidence.** A typed client describes what the server *declares*. Other plugins can filter REST responses (`rest_post_dispatch`). The decoder turns that from silent drift into a run-time error; it does not prevent it.
- **Part B, repeating the port.** The strongest risk is momentum: a neutral model invites "just one more subsystem". The checkpoint in 3.7 exists to stop that.
- **Part B, premature neutrality.** Designing `wordpresshx.api` for imaginary backends can make it worse for the PHP one. The rule "two backends, PHP and in-memory" is concrete; anything beyond it is speculation until the host experiment.
- **Part B, target maturity.** Rust and Go targets are pre-1.0 by their own statement. A server on them inherits every gap in database, HTTP and concurrency support.
- **Part B, semantics that look pure and are not.** PHP string functions are byte-based, array ordering and integer-string key coercion are observable, and PCRE differs from other regex engines. Any kernel needs a differential test against PHP, as `AGENTS.md` already demands of reflaxe.php.
- **Part B, licence.** WordPress is GPL-2.0-or-later. Code ported from core, as opposed to written from a specification, carries that licence. The port recorded this concern (`../wordpresshx-port/docs/operations/license-provenance.md`). [unverified in detail: I did not read that file's conclusions]
- **Unknown: demand.** I found no evidence, inside the project or outside, of a user asking for WordPress plugins on a non-PHP runtime. EmDash and Pursae show interest in WordPress-like systems off PHP, but both chose to drop PHP plugins, and neither shows demand for running a *WordPress* plugin elsewhere.

## 5. Proposed follow-up tasks for Beads

All are children of `wordpresshx-khj.2` unless noted. None should be scheduled ahead of `wordpresshx-khj.1`.

| # | Title | Acceptance (one sentence) | Priority | Depends on |
| --- | --- | --- | --- | --- |
| 1 | Typed REST client for a plugin's routes, in Haxe, emitted as an npm package by genes-ts | Recipe Cards' build writes a client package that passes the five checks in section 2.7 of this report | P3 (it is the browser-client half of `wordpresshx-sdk-054`; link the two) | `wordpresshx-sdk-plan.7.1`; ideally `wordpresshx-khj.1.7` |
| 2 | Export block attribute and settings types in the plugin's client package | A strict TypeScript consumer reads `CardAttributes` and the option types, and fails to compile after a Haxe rename | P3 | task 1; PR #63 (`wordpresshx-khj.1.5`) |
| 3 | Genes: check doc comments, output size and declaration precision for a small published library | A WordPress-free fixture in `../genes` shows Haxe doc comments in the emitted declarations and a size budget, or a Genes issue is filed for each gap | P3 | `wordpresshx-sdk-plan.7.1` |
| 4 | Rule: every `wordpresshx.api` function has a PHP backend and an in-memory backend | A test fails when a public API function lacks either backend, and a plugin unit test runs under `--interp` | P2 (it serves plugin testing now) | `wordpresshx-khj.1.25`, PR #62 |
| 5 | Experiment: Haxe block parser and serializer on PHP and JavaScript, then Rust and Go | The parser matches core's PHP parser on Gutenberg's fixture corpus on PHP and JS, and a note records what reflaxe.rust and reflaxe.go could and could not compile | P4 | none (pure Haxe); reflaxe.php may not admit it yet, stock Haxe PHP will |
| 6 | Experiment: serve a WordPressHx plugin's REST routes from Node off the plan and the in-memory API | A fixed request list gets the same status and body from the Node host and from WordPress 7.0 for Recipe Cards, and the differences are listed | P4 | task 4; `wordpresshx-khj.1.22` |
| 7 | Decision record: port or no port | An ADR records the results of tasks 5 and 6 against the four conditions in section 3.7 and the owner's decision | P4 | tasks 5 and 6 |
| 8 | Document the consumer story in `docs/why-wordpresshx.md` once task 1 ships | The "Two languages share no types" section shows the generated TypeScript client with its test named | P3 | task 1 |
| 9 | Headless reference: a NextJsHx page reads a WordPressHx plugin route through the Haxe client | The page compiles from Haxe only and renders the route's data in the existing Next.js test lane | P4 (fold into `wordpresshx-sdk-113`) | task 1 |

Explicit non-tasks, so nobody files them later without new evidence: a TypeScript authoring SDK for blocks; reviving `wordpresshx-port`; porting `wpautop`, KSES or shortcodes; a Rust or Go WordPress runtime.

## 6. Sources

### Repository sources (read on 2026-12-03)

WordPressHx (`main` at `57ce228`):

- `AGENTS.md:215-262` (Genes and downstream ownership); "Smallest Effective Design" and "Prefer Executable Contracts" sections.
- `README.md:1-12` (does not replace WordPress; status), route and adapter description.
- `docs/why-wordpresshx.md:267` (no typed browser client yet), `:277` (three compilers), `:384-389` (direction: a WordPress model separate from PHP).
- `packages/cli/project-api/wordpresshx/plan/PluginPlan.hx:8-11`, `:25`, `:41-45`, `:111-139`; `PluginPlanRules.hx:1-10`; `PhpTargetRules.hx:1-12`.
- `packages/gutenberg/README.md` (Genes 1.41.4 pin, library retention contract, JavaScript caller); `packages/gutenberg/haxe_libraries/genes-ts.hxml:1`.
- `docs/adr/006-semantic-plan-and-emitter-contract.md:269` (future NextJsHx renderer).
- Beads: `wordpresshx-khj.2`, `wordpresshx-khj.1.1`, `.1.22`, `.1.23`, `.1.25`, `wordpresshx-sdk-plan.7`, `.7.1`, `.7.6`, `wordpresshx-sdk-054`, `wordpresshx-sdk-113`; memories `owner-direction-ts-and-port`, `owner-goal-production-devex`, `ai-native-authoring-vision`, `sdk-full-port-alternative-positioning`, `wordpresshx-port-bounded-reuse`, `unified-haxe-solutions-ecosystem`.
- Pull request #62 description (`wordpresshx.api`), open on 2026-12-03.

Genes (`../genes`, `v2.3.6-1-g51bb8916`):

- `README.md` (two output modes, readiness statement, feature list).
- `docs/OUTPUT_MODES.md:20-31`, `:124-160`; `docs/PACKAGING.md`; `docs/typescript-target/TYPING_POLICY.md:18`, `:202`, `:227-256`; `docs/typescript-target/INTEROP.md`; `docs/typescript-target/REACT_HXX.md:1-12`; `docs/typescript-target/MINIMAL_RUNTIME.md`; `AGENTS.md:244-245`, `:417-422`.
- `git rev-list --count v1.41.4..HEAD` = 225.

NextJsHx (`../nextjshx` at `0beafd1`): `README.md`; `docs/codecs.md`; `docs/mixed-language-adoption.md`.

WordPressHx Port (`../wordpresshx-port` at `7fdda0a`, last commit 2026-07-16): `README.md`; `docs/adr/ADR-004-haxe-semantic-authority-and-native-provider-policy.md` (Context, Decision, `:105-127`); `docs/adr/ADR-015-wphx-php-backend-strategy.md`; `docs/operations/progress-matrix.md` ("Super Progress"); `manifests/inventory-summary.v1.json`; `find src -name '*.hx'` (105 files, 15,233 lines).

WordPress core counts: `../wordpress-develop` at tag `7.0.0` (`26b68024`), `find` and `grep -E` over `src/**/*.php` excluding `wp-content`.

Sibling targets: READMEs and `git log` of `../haxe.rust`, `../haxe.go`, `../hx2go`, `../haxe.elixir.codex`, `../haxe.ruby`, `../haxe.c`, `../haxe.ocaml`, `../reflaxe` (v3.0.0, last commit 2026-03-21), `compiler/reflaxe.php/README.md`.

### External sources

Read on 2026-12-03 by a research sub-agent through web search and fetch; I did not re-open each page myself. Items marked (snippet) were seen only in search results.

Scale and ecosystem:

- W3Techs, WordPress usage: https://w3techs.com/technologies/details/cm-wordpress
- GitHub language statistics for wordpress-develop: https://api.github.com/repos/WordPress/wordpress-develop/languages
- Plugin count (API `info.results`): https://api.wordpress.org/plugins/info/1.2/?action=query_plugins&request[per_page]=1
- Theme count: https://wordpress.org/themes/
- "more than 3000 available hooks": https://learn.wordpress.org/lesson/determining-the-correct-hook/
- Machine-readable hook list: https://packagist.org/packages/wp-hooks/wordpress-core

PHP idioms:

- `WP_Hook`: https://developer.wordpress.org/reference/classes/wp_hook/
- `maybe_unserialize()`: https://developer.wordpress.org/reference/functions/maybe_unserialize/
- Pluggable functions: https://developer.wordpress.org/reference/files/wp-includes/pluggable.php/
- Block parser, PHP and JavaScript from one specification: https://github.com/WordPress/gutenberg/tree/trunk/packages/block-serialization-default-parser
- SQLite Database Integration: https://wordpress.org/plugins/sqlite-database-integration/ and https://github.com/WordPress/sqlite-database-integration

PHP on other hosts and other PHP implementations:

- WordPress Playground: https://github.com/WordPress/wordpress-playground ; limits: https://developer.wordpress.org/playground/developers/limitations/
- `wp-now` deprecation: https://github.com/WordPress/playground-tools/tree/trunk/packages/wp-now
- Automattic Studio: https://github.com/Automattic/studio
- FrankenPHP and the PHP Foundation: https://thephp.foundation/blog/2025/05/15/frankenphp/
- HHVM ends PHP support: https://hhvm.com/blog/2018/09/12/end-of-php-support-future-of-hack.html
- WordPress drops HHVM from testing: https://make.wordpress.org/core/2017/05/25/hhvm-no-longer-part-of-wordpress-cores-testing-infrastructure/
- PeachPie: https://github.com/peachpiecompiler/peachpie ; WpDotNet: https://github.com/iolevel/wpdotnet-sdk
- KPHP: https://github.com/VKCOM/kphp ; Uniter: https://github.com/asmblah/uniter
- phprs (snippet): https://docs.rs/crate/phprs/0.1.12

Rewrites and successors:

- Cloudflare EmDash announcement: https://blog.cloudflare.com/emdash-wordpress ; 1.0 and plugin registry: https://blog.cloudflare.com/emdash-cms-plugin-registry/
- Matt Mullenweg's reply: https://ma.tt/2026/04/emdash-feedback/
- Pursae: https://github.com/pursae/pursae
- Automattic wordpress-rs: https://github.com/Automattic/wordpress-rs
- ClassicPress (snippet): https://w3techs.com/technologies/details/cm-classicpress
- Faust.js (snippet): https://github.com/wpengine/faustjs

Haxe:

- Haxe downloads (4.3.7): https://haxe.org/download/ ; 5.0.0-preview.1 changelog: http://haxe.org/download/version/5.0.0-preview.1/
- Target support levels: https://github.com/HaxeFoundation/haxe/wiki/Target-Support-Level
- Reflaxe targets by stars and last push: https://api.github.com/search/repositories?q=reflaxe+in:name&sort=stars&per_page=30
- reflaxe.rust: https://github.com/fullofcaffeine/reflaxe.rust

WordPress and TypeScript today:

- Gutenberg TypeScript conversion, tracking issue: https://github.com/WordPress/gutenberg/issues/67691
- wp-json-schemas and `wp-types`: https://github.com/johnbillion/wp-json-schemas
- `block.json` schema: https://raw.githubusercontent.com/WordPress/gutenberg/trunk/schemas/json/block.json
- WP OpenAPI plugin: https://wordpress.org/plugins/wp-openapi/

Not verified, and so not relied on: an independent line count of core; the exact number of hooks and functions from a published source (the counts in 3.1 are mine); the status of Quercus, JPHP, Phalanger, RoadRunner and Swoole; Ghost, Frontity, Calypso, WPGraphQL and static exporters; anything public about Automattic's Spacefast; any statement by WordPress leadership about rewriting core in another language; whether the DefinitelyTyped `@types/wordpress__*` packages are current.
