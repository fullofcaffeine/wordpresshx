# Research: a complete port of WordPress, WordPress Playground, and projects that could grow from this one

Date: 2026-12-26. Tracker: `wordpresshx-khj.2.23` (research epic `wordpresshx-khj.2`). Status: research only. Nothing here is scheduled or decided, and none of it may displace the production goal (`wordpresshx-khj`).

The owner asked whether there is a path to a complete port of WordPress through this project, perhaps as a spin-off, and whether that could improve WordPress Playground or start similar projects. Six AI research agents wrote independent memos, two others attacked them from opposite sides, and a last one wrote this report. A reviewer on another vendor's AI model answered the same question without seeing any of it (section 9). It continues part B of [the study of 2026-12-03](typescript-edition-and-wordpress-port.md).

Marks: **[verified]**: the report's author opened the file or page. **[panel]**: another panel member opened it. **[checked]**: checked again after the panel, for this version. **[inferred]**: judgment. **[unverified]**: nobody confirmed it. Unmarked verdicts are the author's judgment. No code was built or run. WordPress counts are at tag 7.0.0. Paths without a repository name are in this repository; `../name` is a neighbouring one.

## 1. The answer

1. **A complete port: no**, if it means a WordPress that leaves PHP and still runs today's plugins: the only way anybody has kept plugins is to run PHP itself, and that uses nothing of ../wordpresshx.
2. **Yes, if**, for a smaller thing that gives most of the practical value: one typed WordPressHx plugin that builds for WordPress and also for a WordPress-compatible host without PHP that other people are building.
3. That needs three things, all missing today: a second backend for the SDK's API and server markup, a host with a stable plugin SDK, and a named person who wants one plugin on both.
4. It ports the plugin, not WordPress core, and it belongs in a spin-off repository that uses published SDK packages.
5. A rewrite of core in Haxe that is delivered as PHP is untested, not refuted, because the earlier port never ran one WordPress test against generated code; it has no user and no end, so not now.
6. **Playground: no**: we found no Playground problem that typed Haxe or a ported part of WordPress would fix, and Playground is moving towards more real server software in the browser, not less PHP.
7. The value runs the other way: Playground can help WordPressHx, first as a "try it" link and as a second place to run its checks.
8. **Other projects: yes**, a few small ones, built on the plugin *plan* (the list of hooks, routes, permissions and options that a plugin registers, known before its code runs) and on the method of comparing two implementations, not on a runtime.
9. Nothing here should displace the first release.
10. Three items are release work, not research: check WordPress 7.1 and 7.2, give the SDK's API an in-memory backend for tests, and ship one Blueprint with a "try it" link.

## 2. What "a complete port" can mean

| Meaning | Existing plugins and themes | Needs first | Verdict |
|---|---|---|---|
| A. A PHP engine written in Haxe that runs unmodified WordPress | All run, in principle | The PHP language, about 700 built-in functions, exact regular expressions; nothing of ../wordpresshx [panel] | No. The .NET engine stopped at WordPress 6.7.1 (2025-02) [panel] |
| B. Core rewritten in Haxe, delivered as PHP, file by file | Work only if each file keeps every behavior that PHP code can see | A compiler that writes core's public shapes. Ours admits 107 of 121 listed capabilities; it refuses general closures, nullable values and try/catch [verified: ../wordpresshx `compiler/reflaxe.php/semantic-capabilities.json`] | Untested. No gain that a site owner sees. Not now |
| C. That Haxe core on Rust, Go or WebAssembly | Do not follow: they are PHP loaded into the same process | B, finished | No |
| D. Haxe core elsewhere, plugins in an embedded PHP | Break: hooks are callbacks that cross the border, which the port's own rule forbids [panel: ../wordpresshx-port ADR-004] | Nothing fixes it | No |
| E. Agents translate the PHP source line by line | As B | One Haxe type for "any PHP value", which the SDK's typing rule forbids | A method, not a destination. It becomes B |
| F. A second host for the typed plugin contract: one plugin, two hosts | PHP plugins do not run there. WordPressHx plugins could | A second backend for the API and for server markup; a host | **Yes, if** (section 4) |
| G. One Haxe source for logic that WordPress writes twice, in PHP and in JavaScript | Not affected | The compiler of B, for a few files | Not a port (section 5) |

F has real hosts since the earlier study. HyScribe, a Rust "drop-in replacement for WordPress", follows WordPress 7.2. It says "WordPress's PHP plugins never run as they are"; a plugin is a WebAssembly package with a manifest of what it asks for, and "hooks keep their WordPress names and argument order" [verified: https://github.com/hyscaler/HyScribe; all self-reported]. One memo called core behavior without PHP "feasible" on this evidence; the review against a yes called that unverified. I agree with the review: the repository exists since 2026-11-25 [checked], and nobody of us ran it. But new hosts ask for plugins written against a declared contract, and a WordPressHx plan is such a declaration [inferred].

## 3. What the earlier port proved, in numbers

- ../wordpresshx-port has 591 commits between 2026-06-19 and 2026-07-16, none since [verified: git log].
- 2,187 tracked files: 650 manifests, 512 receipts, 386 tool files, and 105 Haxe files with 15,233 lines [verified by count]. That is about 16 lines of checking tools for each line of Haxe [panel].
- One real WordPress file was generated whole: `wp-includes/class-http.php`, 367 bytes [verified: `manifests/wphx-php/whole-file-class-http.v1.json:13-16`].
- Its score is 46.4% by its own weights. 29.5 of those points are governance and compiler foundations; browser ownership is 0 [verified: `docs/operations/progress-matrix.md:15-25`]. The WebAssembly profile is "not seeded" [verified: line 422].
- **No WordPress test ever judged generated code.** The upstream test lane ran 44 groups on a "vanilla" and a "candidate" tree. Both were checkouts of the same WordPress commit, and the candidate's list of generated files is `active_overlays: []` [verified: `tools/upstream/provision-phpunit-ratchet-env.mjs:124-127`, `:354`].
- It paused porting to write its own compiler, "even if that slows broad Core porting temporarily" [verified: `docs/adr/ADR-016-wphx-php-compiler-adoption-track.md:13`]. No decision to stop is recorded [panel].

The scale it never reached: 1,270 PHP files [verified] with 600,934 lines [panel]; 1,088 PHPUnit files [verified], which load all of WordPress with a database before any test [verified: `tests/phpunit/includes/bootstrap.php:261`, `:301`]; 595 PHP files changed between 6.9.0 and 7.0.0 [verified: git diff]. WordPress is now at 7.2, with 7.1.5 and 7.0.9 maintained [verified: api.wordpress.org/core/version-check/1.7/].

**What this proves.** The port's method does not converge; it does not prove that a port is impossible. The earlier study said a second attempt "would meet the same wall"; one memo answered that the port's seven feasibility gates passed. Neither holds: the gates checked PHP shells with Haxe value code behind them [verified: `docs/adr/ADR-001-php-emission-architecture.md:36-42`], and the wall was a choice about the quality of visible PHP. Meaning B is untested.

Reusable [panel]: the compiler, a parsed list of 17,182 public WordPress entries, and the two-tree test harness.

## 4. The best path to a yes

**Size is not the question; the judge is.** In 2026 one team moved 535,496 lines from Zig to Rust with agents, judged by about 60,000 tests written in a third language, and retired the original [panel: bun.com/blog/bun-in-rust]. WordPress's tests are PHP that calls PHP and cover 52.81% of lines [verified: api.codecov.io/api/v2/github/WordPress/repos/wordpress-develop/]. The original keeps moving, and plugins depend on behavior that no test writes down. A port that emits PHP can run the upstream tests unchanged: the one structural advantage of a Haxe route, and only for meaning B.

The path goes to meaning F, the only one with a possible user.

| Step | What is built | The result that stops it |
|---|---|---|
| 0 | The release. Inside it, an in-memory backend for `wordpresshx.api` (`wordpresshx-khj.1.25` in the earlier study): today a test that calls `Posts` or `SiteInfo` fails on each target [verified: ../wordpresshx `docs/what-works.md:389`]. Rule: each API function has both backends, and the plan names no PHP construct | None. It is release work |
| 1 | The paper test of section 7. Done: 10 of the 11 parts have a counterpart | Fewer than half of the declarations map |
| 2 | A second lowering of server markup, to JavaScript through ../genes. Then one route of Recipe Cards, the SDK's example plugin, under Node on the in-memory backend, compared with WordPress for a fixed list of requests | The list of WordPress behaviors that the plan does not describe keeps growing. Then the backend stays a test double |
| 3 | The same plugin built as a package for one real host, compared with its WordPress ZIP | The host's plugin SDK changes faster than the build can follow |
| 4 | A spin-off repository that uses published SDK packages | No named user. Stay at step 2 |

**If somebody wants meaning B**, one small step is missing: put one generated file into the candidate tree and run the 44 upstream groups. It stops if the file needs the stock Haxe runtime, is slower than core's, or passes only after tests are repaired by hand. Rules for any such run: freeze the judge first, hide a share of it from the porting agents, measure it with planted faults, and count only cases on code that replaced the original.

**Never start** meanings A and D.

**Which part of core first? The panel disagreed three ways.**

- *The block parser, through the `block_parser_class` filter.* Rejected. Core's parser test builds `new WP_Block_Parser()` directly [verified: `tests/phpunit/tests/blocks/wpBlockParser.php:63`], so no upstream test would judge a plugin's parser.
- *The HTML API, about 15,000 lines.* Rejected. Core loads its 14 files with plain `require` lines, with no filter [verified: `src/wp-settings.php:265-278`], so it can run only beside WordPress, and our compiler refuses its shape.
- *About twenty pure functions, the original and the generated one loaded into one PHP process under two names and compared on random input.* Accepted, if the method is ever measured. It needs no replacement point, both sides use one regular-expression engine, and WordPress offers no stronger judge. Report the differences that remain after the fixed tests pass, for each 1,000 lines.

Two memos disagreed on which compiler counts. Both are right, at different borders: a plugin behind a WordPress filter may use Haxe's own PHP output, which the SDK already ships for plugin callbacks [verified: `docs/what-works.md:381`]; a file that replaces a core file needs native arrays and no runtime, so only our compiler counts.

**Corrections to the earlier study** (`docs/research/typescript-edition-and-wordpress-port.md`, part B). Its conclusion holds; four points change. "Would meet the same wall" (line 185) is not supported. Its first experiment, a block parser compiled also to Rust and Go, should be dropped. Its reason "a preview in the browser without PHP-on-WebAssembly" (line 272) falls: that preview exists. And `wpautop`-like functions are the best place to test parity, not the worst.

## 5. Playground

Playground runs unmodified WordPress on a PHP interpreter compiled to WebAssembly, with SQLite. A Blueprint is its JSON file that sets a site up.

**What we can give it, ranked. Nobody asked for any of it, and for SQL translation, download size, start time and networking no help is possible [panel].**

1. Bug reports: each difference between our Docker run and a Playground run of the same checks is a fault in one of the two.
2. A checker for logic that upstream writes twice. Gutenberg says its JavaScript slug function is "only designed to approximate" PHP's [verified: ../gutenberg `packages/url/README.md:71`] and marks constants "Keep in sync" with a PHP class [verified: `packages/block-editor/src/hooks/layout.js:52`]. It needs our comparison method, not Haxe.
3. One Haxe source for such twins: no. Two memos saw an opening in Playground's two Blueprint runners. Upstream closed it by deleting one: "The PHP runner is no longer part of a supported launch path" [verified: github.com/WordPress/wordpress-playground/pull/4011, merged 2026-07-11].

The trend also runs against a port for Playground. Its experimental build with real server software on a kernel in the browser needed 7.53 s for a cold load in October. On 2026-12-22 it reached 2.94 s, with fixes not yet pushed, against 1.59 s for today's Playground, on one fast laptop with local files [verified: github.com/WordPress/wordpress-playground/discussions/4467].

**What it can give us, ranked.**

1. **A "try it in the browser" link at the first release:** one Blueprint, the ZIP as a release asset, one link [panel]. Whether Recipe Cards runs there is [unverified].
2. **A second place to run checks, without Docker:** PHP 7.4 to 8.5, WordPress 6.3 and later [verified: developer.wordpress.org/playground/handbook/guides/e2e/]. The SDK is tested only on WordPress 7.0 [verified: ../wordpresshx `README.md:12`]. The Playground memo put this first for 7.1 and 7.2; the review against a yes said a Docker image first. I decide for Docker first: it is the kind of evidence the project already trusts, and SQLite with WebAssembly PHP differs by design, so Playground is an added scorecard, never a replacement.
3. **A preview button on each pull request** [panel]. It publishes each ZIP while the README says "do not ship with it" [verified: `README.md:12`], so wait for a published package.
4. **`wphx build` writes a Blueprint** for the preview button of the WordPress.org plugin directory, once authors publish there [panel].
5. **Playground as a second provider for `wphx dev`.** The quick start needs Docker and Linux or macOS [verified: `README.md:120`]. The largest gain for a newcomer and the largest work, so after the release.

## 6. New projects, ranked

| Rank | Project | Smallest version | Home | Stops when |
|---|---|---|---|---|
| 1 | Playground as a second runtime for the SDK's checks, with a Blueprint written from the plan | The Recipe Cards ZIP on the Playground CLI with WordPress 7.2, HTTP checks only | ../wordpresshx | The differences come from SQLite or WebAssembly by design. Then previews only |
| 2 | Hook facts sent upstream: 37 places where core passes another type than its docblock says [verified: `scripts/wordpress-hooks/overrides.json`] | Three docblock patches, checked again on trunk; 20 of the 37 rest on a source line only [panel] | Upstream | Core declines them |
| 3 | A summary and a diff of what a plugin registers. (a) The diff of two plan summaries, already planned. (b) For any PHP plugin, a must-use plugin that records routes, permission checks and hooks in a booted Playground | (a) on two versions of Recipe Cards | (a) ../wordpresshx; (b) a new repository without Haxe, after the release | Two boots of one version give different summaries. Demand for (b) is [unverified] |
| 4 | Tasks for the public WordPress agent benchmark, made from the mistakes that the SDK catches | Five tasks in plain PHP | Upstream; results in ../wordpresshx | Models pass all five, which would also weaken the SDK's own case. The benchmark has no network, so the SDK cannot build there yet [panel] |

Fifth is meaning F itself, as a spin-off: sections 4 and 7.

## 7. The first experiment, and its result

The panel proposed a test on paper for meaning F: take each part that Recipe Cards declares and find its counterpart in the plugin documentation of the most active host without PHP. It wrote down its expectation first: 8 of 11 parts. The blocks and the settings page would be missing, because the host's compatibility page does not name them.

The test was then done from the plugin documentation of HyScribe v0.2.10 (its `README.md`, `docs/EXTENSIONS.md` and `docs/extensions/javascript/plugins.md`). **10 of the 11 parts have a documented counterpart** [checked], two more than expected: the blocks and the settings page are there. The missing one is a filter.

| Recipe Cards declares | HyScribe's counterpart |
|---|---|
| The action `init` | The plugin's own `init` |
| The filter `the_title` | **Not found.** Plugins attach filters under WordPress's names, such as `the_content`, but the documentation does not name `the_title`, and the function that makes a title runs only WordPress's own filters (`crates/hyscribe-render/src/post.rs`) |
| 6 REST routes, each with a permission | Routes with a permission callback, checked arguments and the REST nonce |
| 2 dynamic blocks | A folder with a `block.json` and a render callback that gets the attributes, the content and the block |
| 1 settings page with 2 options | The settings API under WordPress's function names; the manifest must ask for each option |

The parts are those of the example on 2026-12-26. Its next version, with a post type and a taxonomy, has counterparts there too. A plugin may be written in JavaScript or TypeScript, which ../genes generates; the host calls that route "tested".

**What this result does not say:**

- It compares documents. Nobody built or ran a plugin there, and every statement about the host is its own.
- No handler of ours runs there today, because `wordpresshx.api` has only a PHP backend and server markup compiles only to PHP. That is the real work, and the larger part of it.
- Translation files for scripts are "not yet" there, and nobody checked whether an editor script that WordPress's build tools make loads in its block editor.
- The project is one month old, and its license is AGPL-3.0 (Apache-2.0 or MIT for its plugin SDK).

**What follows:** the question stays open, as a possible second output of `wphx build`. Step 2 of section 4 waits for the release, and no port work starts.

## 8. Decisions for the owner

1. **Start a port of core, in any of the meanings A to E?** Default: no. Record that B is untested, not refuted; the trigger is a named user who needs Haxe-owned core. Keep ../wordpresshx-port read-only.
2. **Keep "one plugin, two hosts" alive?** Default: yes, as the two rules of step 0, not as a project. Decide on a spin-off, in its own repository, only when a host has a stable plugin SDK and a named person asks.
3. **How to check WordPress 7.1 and 7.2 for the release?** Default: a Docker image first, then a Playground lane as a separate scorecard.
4. **Use Playground at the release?** Default: one Blueprint and a "try it" link, after one run shows that Recipe Cards works there. No pull-request preview until a package is published.
5. **Send anything upstream now?** Default: three hook docblock patches after the release-critical work, and a note in the earlier study that points to this report. Offer no generated code to Playground or core.

## 9. A second, independent opinion

The reviewer on another vendor's AI model agrees on the main points:

- No honest path replaces PHP and keeps today's PHP plugins and themes running. A Haxe core that is delivered as PHP is what ../wordpresshx-port already explored, and its 46.4% is mostly groundwork.
- Haxe should not replace Playground's engine. Playground gives WordPressHx demos without Docker, beside the checks with Docker and not in their place.
- The first practical step is to run the Recipe Cards ZIP in Playground and to compare it with the Docker run. It expects at most two small problems.

It differs on the best new project. It ranks a compiler for shared data rules first, because Playground had two Blueprint runners, one in TypeScript and one in PHP. That reason no longer holds: Playground stopped shipping the PHP runner on 2026-07-11 [checked: https://github.com/WordPress/wordpress-playground/pull/4011]. Its second project, a public catalog of WordPress's hooks, fits rank 2 of section 6. It did not know of HyScribe.

## 10. What nobody checked

- Whether Recipe Cards runs on Playground at all.
- Any claim of HyScribe by running it.
- Demand. Three studies found no request to run a WordPress plugin without PHP.
- The pure share of core: text counts gave 5% to 11.9% of lines; nobody built a call graph.
- How many planted faults WordPress's tests catch.
- The speed of any Haxe-generated code against core's.
- Whether upstream would accept docblock patches, and whether the benchmark allows a build step.
- Playground's start time for our checks.
- The report on the SDK in other languages ([same date](sdk-in-other-languages.md)) was not compared with this one by the panel. The two agree: the release first, no second edition, no spin-off without a user.
