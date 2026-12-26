# Research: what a spin-off of WordPressHx would look like

Date: 2026-12-26. Tracker: `wordpresshx-khj.2.23`. Status: research, with two decisions at the end. None of it comes before the first release (`wordpresshx-khj`).

The owner asked what the possible spin-offs would look like. Two AI research agents answered separately, one from the user's side and one from the code. A third tried to break both answers and decided where they disagreed; it also proposed the words of the two decisions. The sources marked **[checked]** were opened again for this page; the others were opened by one of the agents. It continues [the report on a port of WordPress](wordpress-port-and-playground.md) and [the report on other languages](sdk-in-other-languages.md).

## The answer

1. **No idea is ready to be a project of its own.** Each is, for now, a feature of WordPressHx, a contribution to somebody else's project, or a note.
2. The first choice of both agents, a tool that shows what a plugin update changes, already exists in part. The review found this after both had missed it.
3. The part that only WordPressHx can do is an exact comparison of two versions of a WordPressHx plugin, before any code runs. That is a feature, and it is planned (`wordpresshx-sdk-plan.8.6`).
4. The claim that typed Haxe gives AI agents a better loop is unmeasured. A comparison of agents with and without WordPressHx is the test (`wordpresshx-sdk-plan.8.7`). It is a measurement, not a spin-off.

## The ideas, in the order to try them

| Idea | What it would be | First step | Who judges it | It ends when |
|---|---|---|---|---|
| Facts about WordPress's hooks | A contribution to WordPress's or PHPStan's rules | Ask in their issue tracker; offer three checked corrections | Their maintainers | They decline |
| What a WordPressHx plugin registers, and what changed between two versions | A feature of WordPressHx | Give the summary that `wphx build` writes a name and version of its own | A recorded start of the plugin in real WordPress | Two starts of one build differ |
| AI agents with and without WordPressHx | A measurement | Write the rules now; after the release candidate, somebody outside the project writes the tasks and hidden tests | Real WordPress | WordPressHx does not win |
| One plugin, two hosts | A second output of `wphx build` | One route of Recipe Cards under Node, with an API backend in memory | The HTTP checks that WordPress passes | The list of behaviors that the plan does not describe keeps growing |
| What any plugin registers and may do | A project of its own, after the second row | Ask three people who update many sites | Pairs of versions with a public security advisory | "WordPress.org does this already", or it misses the change in the advisory |
| Checking that PHP and JavaScript agree | A test offered to Gutenberg | One difference that a maintainer confirms | A Gutenberg maintainer | Three reports are closed as intended |
| The compiler from Haxe to PHP | An internal package | None new | Haxe's interpreter | As a product, now: 14 of its 121 listed capabilities are not admitted |
| Typed hooks for WooCommerce | An add-on package | None | An author outside the project | Nobody asks |

Dropped: a TypeScript front end, WordPress core in Haxe, and the way of working as a product.

## How two of them would look

These are sketches. No code exists for them.

**What changed between two versions of a plugin:**

```text
$ wphx diff recipe-cards-1.0.zip recipe-cards-1.1.zip
+ route  GET recipe-cards/v1/export   permission: everybody
~ route  GET recipe-cards/v1/kitchen  edit_posts -> everybody
= hooks: init, the_title
```

For a WordPressHx plugin the permission is data that the author declared, so this can be exact. For any other plugin the permission is a PHP function. A tool can say that there is one, not what it allows.

**One plugin, two hosts:**

```text
$ wphx build --host <other host>
6 routes, 2 blocks, 2 options
warning: the filter the_title has no counterpart on this host
```

## What the review found

- **WordPress.org reviews every release since September 2026.** A release waits, at present 6 hours, while "several AI models together with Jetpack Scan" analyze its changes **[checked]** (https://make.wordpress.org/plugins/2026/09/09/automated-security-review-for-plugin-releases/). Plugins sold elsewhere are not covered.
- **Routemark**, a plugin of 2026-10-29, lists each route of a site and flags the open ones. Its paid add-on has "snapshots with a diff of what each plugin update changed" **[checked]** (https://wordpress.org/plugins/routemark/). It and Patchmark, by the same author, show almost no active installations yet. Both are weeks old, so that says little about demand.
- **The need is real.** An update of August 2025, described as "Check compatibility with WordPress version 6.8.2", added a backdoor with a route open to everybody **[checked]** (https://anchor.host/someone-bought-30-wordpress-plugins-and-planted-a-backdoor-in-all-of/).
- **A prototype can pass while the product is useless.** Comparing Recipe Cards with a twin that this project wrote says nothing about strangers' plugins.
- **EmDash**, a WordPress-like system in TypeScript, ships an agent skill that ports WordPress plugins **[checked]** (https://github.com/emdash-cms/emdash/tree/main/skills). It is the rival of "one plugin, two hosts".

## Which language for such a tool?

Its users need no Haxe, because it reads other people's PHP. The tool can still use it:

- **The recorder**, which runs inside WordPress, is one short PHP file. It reads untyped arrays and closures, which this project's rules and its PHP compiler do not admit.
- **The comparison and the report** are data in, text out. Written in Haxe, `wphx` and the separate tool share them, and `wphx test --targets interp,php,node` checks that PHP and Node agree.
- **A rule for PHPStan or a test for Gutenberg** is written in the language of that project, or it cannot be merged.

## Where typed Haxe helps an agent, as far as we know

- WordPress has PHP, JavaScript and `block.json`, and no check across them. There the compiler can catch what nothing else does.
- Where TypeScript already checks most of an application, the gain looks small.
- Published studies agree in direction. GPT-5 solved 39% of the tasks in a rare typed language alone and 96% with feedback from the compiler and tests **[checked]** (https://arxiv.org/html/2602.11481). More detailed type errors took one setup from 33.5% to 52.8%, and a stronger one from 92.8% to 95.7% **[checked]** (https://arxiv.org/html/2606.01522v1).
- Against it: a rebuild takes 4 to 6 seconds here, and models know rare languages less well.
- Nobody found a study of a typed SDK over a platform that checks little.

## Before any other project can use a contract of WordPressHx

1. The contract has its own name, and a version that changes only with its shape. Today the internal plan and the summary share one name, `wordpress-hx.plugin-plan.v29`, and have different shapes.
2. It is published.
3. It can name more than one WordPress version.
4. A stranger can test against it.

## The owner's decisions, 2026-12-26

1. These words replace "no spin-off until a small prototype works and a real person wants it":

   > **No spin-off yet.** An idea gets its own name and repository only when three things are true: a named person outside the project has used the prototype and wants to keep it; the prototype has passed a check that this project did not write; and its users need no WordPressHx. Ask first when a question costs less than a prototype.

2. The comparison of AI agents with and without WordPressHx is the first work after the release candidate, before any spin-off. Only its rules are written before the release. An author who has not seen the SDK chooses the tasks and writes the hidden tests. A pilot of two tasks measures the cost, and the owner chooses the model and approves the budget before each paid step.

The other rows of the table are proposals.
