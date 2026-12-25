# What the Haxe layer makes possible

Research of 2026-12-23, not a list of features. Six AI agents looked for uses of WordPressHx beyond "a typed way to write plugins", and checked each idea against the code. [What works today](../what-works.md) is the list of features.

**The short answer.** The strongest uses share one idea: **something that must be the same in PHP and in the browser is written once, and a compiler keeps both sides in step.** That is awkward in PHP plus TypeScript, where it is written twice. It is also where AI agents go wrong most easily, because no error tells them about the second copy.

Each idea has one of three verdicts:

- **Works**: the code or an experiment shows it. An experiment is not yet a tested feature.
- **Small step**: the parts exist, and a named piece is missing.
- **Bigger bet**: weeks of work with a real risk.

## For AI agents

| Idea | Verdict | What there is, or what is missing |
| --- | --- | --- |
| An agent repairs its own code from `wphx check --json` | Works | Each checked mistake has a code, a place and a fix (`packages/cli/scripts/test-diagnostic-positions.py`) |
| New projects explain themselves to an agent | Works | `wphx new` writes an `AGENTS.md` with the commands, the API and the limits, and CI builds its examples (`packages/cli/scripts/test-agent-instructions.py`). In one trial, a fresh agent built a library plugin with only this file. It needed four repairs, and its tests passed at their first run |
| Agents also **use** the plugin | Small step | A typed route becomes an ability of WordPress's [Abilities API](https://developer.wordpress.org/news/2026/02/from-abilities-to-ai-agents-introducing-the-wordpress-mcp-adapter/) with one argument, and WordPress 7.0 runs it from PHP and over REST (`scripts/scaffold/test-plugin-rest.py`). Missing: a trial with a real agent, and a repeated test with the MCP Adapter plugin |
| Review by contract, not by code | Small step | A diff of routes, permissions, hooks and options: "permission widened: GET /kitchen" (`wordpresshx-sdk-plan.8.6`) |
| Several agents build one plugin | Small step | One agent owns the declaration in `Site.hx`; the others fill in handlers and views, and the compiler checks each against it. No run is recorded yet |
| Agents build better plugins here than in plain PHP | Not known | No trial has compared the two. Current models forget few escapes in simple tasks, so the expected gain is in changes that touch PHP, JavaScript and `block.json` together (`wordpresshx-sdk-plan.8.7`) |

## One rule in PHP and in the browser

A price, a booking deadline or a form check can be one plain Haxe function. Both compilers already take the same module. In our experiments, whole-number arithmetic, sorting and money in cents gave equal results. These did not:

- the length of a text with emoji;
- `\w`, `\d` and `.` in a regular expression on text that is not ASCII;
- the order of the keys of a `Map`: the interpreter's differs from PHP's and the editor's, which agree;
- a fraction written as text, and whole numbers above 2,147,483,647.

**Rules compared on PHP and JavaScript: works.** `wphx test --targets interp,php,node` runs a project's tests on all three and names the test, the target and the line where they differ ([how](../../packages/cli/README.md#run-the-tests-on-php-and-javascript-too)). It compares only what a test checks. No other WordPress tool we know of offers that check.

## One view on the server and in the browser

We compiled one markup function to escaped PHP and to React. The results matched on simple input, and differed where WordPress and React treat an entity such as `&amp;` differently.

- **Block preview and front end from one view: small step** for views without state. The preview could no longer drift from the page.
- **WordPress's Interactivity API: bigger bet, and the best fit.** Its guide says that derived state has to be [repeated in PHP](https://developer.wordpress.org/block-editor/reference-guides/interactivity-api/core-concepts/server-side-rendering/). With two compile targets, it would be written once, and a directive that names a missing value would not compile (`wordpresshx-sdk-067`).
- **Server rendering for React without Node, with hydration: bigger bet**, and only for pure views. A component that needs hooks or an npm package cannot run in PHP.

## React and TypeScript

- **Any React component inside HXX: works in an experiment.** A few typed lines bind a component from npm or from your own `.tsx` file, and the output is a plain import and a plain JSX tag. Missing: a test in the real editor, and a place to declare the npm package.
- **Porting a React block with an agent: small step.** The original is the judge: the same `block.json`, its saved posts still valid in the editor, and the same WordPress checks passing on both.
- **Moving back to React:** the emitted TSX is readable, but it still holds Haxe classes. It is good for review, and not yet a source that a React team would want to own.

## Our own PHP compiler

One small class of order rules became 2.5 KB of strict, typed PHP with `reflaxe.php`, against 109 KB with Haxe's standard PHP target, which brings its library. Plain PHP code can call it.

- **Typed PHP libraries for teams that never see Haxe: works for a small subset.** Class names are still generated ones.
- **Plugins without Haxe's PHP library: bigger bet.** It would remove most of the size difference in [the cost comparison](../../benchmarks/costs.md).

## WordPress and Next.js in one app

[NextJsHx](https://github.com/fullofcaffeine/nextjshx) writes Next.js apps in the same language. In an experiment, one module of record types went unchanged through both: WordPressHx took it as the body and answer of REST routes, and NextJsHx made TypeScript types and decoders from it. No adapter joins the two projects yet.

```text
            shared Haxe: records, rules, cache tags
                 |                        |
          WordPress plugin            Next.js app
   content, users, editing, REST   customer screens, forms
                 +---- typed client ------+   (missing)
```

**What it could remove:** validation written twice, cache tags that do not match, and fields that disappear without an error. **What it only moves:** login, secrets, preview links and two deployments.

**The demo that would prove it** is a studio that sells workshops. Staff plan sessions in wp-admin, customers book in a Next.js app, and "book up to 48 hours before" is one function. Change it to 24, and the admin text, the REST answer and the booking form change together. Add a field on one side only, and the other side does not build.

**When not to do it.** A content site is simplest in WordPress alone. For core posts and pages with a TypeScript team, Next.js with WPGraphQL is mature. The mix pays off when you write your own routes, post types and rules.

**The role of Caf.** A [CML](../architecture/haxe-first-site-authoring.md) description can hold what neither code base says: the journeys, what is left out on purpose, who may change the shared rules, and which checks prove both halves together. It belongs to the app, and never becomes a dependency of a plugin.

## The order we recommend

1. `AGENTS.md` in new projects (done), then the agent trial against plain PHP. It decides whether the main promise is true.
2. Rules compared on PHP and JavaScript. Most of the ideas above rest on this. (Done: `wphx test --targets`.)
3. The typed client for a plugin's routes, then the workshop demo with Next.js.
4. Abilities from typed routes (done, without an agent trial), and React components from npm.
5. The Interactivity API.
