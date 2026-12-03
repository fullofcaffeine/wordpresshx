# wordpress-hx-sdk

`wordpress-hx-sdk` is a typed Haxe SDK and build toolchain for authoring ordinary WordPress plugins, themes, blocks, editor extensions, REST APIs, and related native artifacts.

It is the application/site-level alternative for teams that want a Haxe-first development experience without replacing WordPress Core. A project may begin with typed interfaces to existing WordPress, PHP, plugin, and browser code, then move only the bounded implementations it chooses into Haxe. A new site may instead use Haxe/HXX as its complete maintained code and configuration surface. Both paths emit ordinary native WordPress artifacts; handwritten PHP and JavaScript are optional interoperability tools, not required authoring layers.

Haxe inline HXX is the primary UI surface: typed components, props, children, slots, WordPress helpers, design refs, and real Haxe expressions lower at compile time to proportionate native PHP/HTML or Genes TSX. The generic PHP compiler owns reusable typed markup lowering; the WordPress profile adds native hierarchy/helper ergonomics. No HXX parser, component registry, VDOM, or template runtime ships with a site. Existing templates and raw/native code remain explicit checked escape boundaries.

Canonical source: [github.com/fullofcaffeine/wordpresshx](https://github.com/fullofcaffeine/wordpresshx).

> **Status: bootstrap / pre-feasibility.** There is no released SDK, supported compatibility profile, installable package, or production-readiness claim yet. The feasibility gates in the product requirements document decide when any narrower claim becomes valid.

## Quick start

This builds the `wphx` command from a clone, builds the example plugin [Recipe Cards](examples/first-vertical/README.md), and runs it in a local WordPress 7.0 site. You need Linux or macOS (CI runs these steps on Ubuntu 24.04; no CI job covers macOS) with:

- Node 22.17.0, which comes with npm 10.9.2. `wphx` accepts only this Node version for now (`wordpresshx-sdk-plan.6.2`).
- Lix and Haxe 4.3.7: `npm install --global lix@15.12.4`, then `lix install haxe 4.3.7 --global`.
- PHP 8 on the command line, Python 3, curl and Git.
- Docker with Compose v2, for `wphx dev`.

```bash
git clone https://github.com/fullofcaffeine/wordpresshx.git
cd wordpresshx
npm --prefix packages/cli run build   # installs the pinned tools, writes packages/cli/build/wphx.js
(cd packages/cli && npm link)         # puts wphx on your PATH
cd examples/first-vertical
wphx build                            # writes the plugin ZIP, dist/recipe-cards.zip
wphx dev                              # starts WordPress 7.0 with the plugin active
```

`wphx dev` prints `✓ wordpress ready at http://127.0.0.1:8888/` (or the next free port). Open `/?rest_route=/recipe-cards/v1/convert/250` at that address: the plugin's REST route, written in Haxe, answers `{"grams":250,"ounces":9}`. Press Ctrl-C to stop `wphx dev`; it removes the site's containers, network and data volumes.

Limits: `wphx dev` does not show the site's admin password yet, so you cannot log in to try the block or the settings page there (`wordpresshx-sdk-plan.6.7`); upload `dist/recipe-cards.zip` to a WordPress 7.0 site of your own instead. Do not run `npm install` in a project: the `@wordpress-hx/cli` dependency it names is not published, and the linked `wphx` stands in for it. [`packages/cli/README.md`](packages/cli/README.md#build-wphx-from-this-checkout) explains the build command.

`bash scripts/examples/test-quick-start.sh` runs these commands without a terminal, in the `haxe (compiler)` CI job: it builds and links `wphx`, builds Recipe Cards, waits for `wphx dev` to print the ready line, checks the route's answer, stops `wphx dev` with Ctrl-C (SIGINT), and checks that the site's Docker containers, networks and volumes are gone.

## What works today

These capabilities are on `main` and runtime-tested in real WordPress 7.0. Each one names the check that proves it. None of them is released or production-supported; the status note above still applies.

- **Typed WordPress hooks in a `wphx`-built plugin.** A plugin lists its hooks in Haxe, with method references instead of callback strings:
  ```haxe
  WordPress.plugin({hooks: [
    Hook.action(Hooks.init, countInit),
    Hook.filter(Hooks.theTitle, filterTitle, Priority.of(5))
  ]})
  ```
  A wrong parameter type, a wrong argument count, or a duplicate registration is a compile error at the line that causes it. The generated PHP uses ordinary `add_action` and `add_filter`, so other plugins can inspect and remove the callbacks. A theme or plugin that calls a filter with too few arguments, or with null, gets the value back unchanged instead of a fatal error. Reviewed hook contracts so far: `init`, `the_title`, `rest_api_init`, `admin_menu` and `admin_init`. Checked by `scripts/scaffold/test-plugin-private-wordpress.sh`, which `scripts/scaffold/test-production.sh` runs.
- **Typed REST routes.** `Rest.get({namespace, path, permission, handler})` takes:
  - a required permission: `Permission.Public` or `Permission.Capability("edit_posts")`;
  - typed path parameters;
  - a typed record response.

  Over HTTP the route returns 200 for an allowed user, 401 or 403 for others, 400 for bad input and 404 for a path that does not match. A query string cannot override a path value. Checked by `scripts/scaffold/test-plugin-rest.py`.
- **An admin settings page with a server HXX intro.** A plugin declares a page under the Settings menu and its settings. A setting's type comes from its sanitize method: `(String) -> String` gives a text field and `(Bool) -> Bool` gives a checkbox. An optional `intro` names a server HXX function in the markup package; the page prints its markup between the heading and the form.
  ```haxe
  // src/greeting/settings/Site.hx
  WordPress.plugin({settingsPages: [
    SettingsPage.options({
      slug: "greeting-settings", title: "Greeting settings", menuTitle: "Greeting",
      capability: SettingsCapability.ManageOptions,
      settings: [Setting.field("greeting_settings_text", "Greeting text", Greeting.cleanText)],
      intro: GreetingPage.intro
    })
  ]})

  // src/greeting/settings/markup/GreetingPage.hx
  public static function intro(greeting_settings_text:String):ServerMarkup {
    return <p>Visitors see this greeting: <strong>{greeting_settings_text}</strong></p>;
  }
  ```
  The intro takes the current value of each setting, named after its option, in the order the page lists them. The generated PHP uses the WordPress Settings API (`add_options_page`, `register_setting`, `add_settings_field`, `settings_fields`, `submit_button`), so WordPress itself enforces the rules; the intro does not replace or change the form:
  - **Capability:** a user without the capability is refused the page and the save.
  - **Nonce:** `options.php` rejects a save whose nonce is invalid.
  - **Sanitizing:** every value passes through the typed sanitize method, also when other code calls `update_option`. A value of the wrong type keeps the stored value.
  - **Escaping:** the stored text is written into the form with `esc_attr`, and server HXX escapes every value in the intro for its position.

  A missing capability, an unknown setting type, a duplicate page or option, or a name without the plugin prefix is a compile error at the line that causes it. So is an intro outside the markup package, one that does not return exactly `ServerMarkup`, and one whose parameters differ from the settings in name, type, number, or order. The markup package's reflaxe.php compile checks the intro again. Limits: the intro is the only server HXX on the page, above the native form (fields still render with the Settings API); only text fields and checkboxes; only pages under the Settings menu that require `manage_options`; `wphx dev` with an intro is untested. Runtime-tested by `scripts/scaffold/test-plugin-settings.py`, which `scripts/scaffold/test-production.sh` runs. Over HTTP it checks an administrator, a subscriber, valid and invalid nonces, the stored values, the intro with the saved values, and a hostile stored value that renders escaped in the form field and in the intro's attribute and text.
- **Server HXX with escaping by position.** A Haxe function declared to return `ServerMarkup` can return markup directly, for example `return <a href={url}>{title}</a>;`. Every value goes through the WordPress escaper for where it appears:
  - text: `esc_html`;
  - attributes: `esc_attr`;
  - URL attributes: `esc_url`, which accept only a validated URL type;
  - allowed rich HTML: `wp_kses_post`.

  Markup supports `<if>`/`<elseif>`/`<else>`, `<for>` over string lists, and numbers in text. Event handlers, inline styles, `<script>` and Interactivity `data-wp-*` attributes are compile errors. Checked by `packages/hxx/scripts/test-server.sh` and, with hostile input in every position, by `packages/hxx/scripts/test-server-wordpress.sh`.
- **Server HXX in a `wphx`-built plugin.** A plugin project keeps its server HXX in the package `<package>.markup`, and a filter callback there can return `ServerMarkup` to WordPress:
  ```haxe
  // src/typed/news/markup/TitleBadge.hx
  public static function decorate(title:String, postId:Int):ServerMarkup {
    return <span class="typed-title" data-title={title}>{title} <small>#{postId}</small></span>;
  }

  // src/typed/news/Site.hx
  WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, TitleBadge.decorate)]})
  ```
  `wphx build` compiles the markup package through reflaxe.php into readable PHP classes in the plugin's own namespace (`Typed\News\Markup`), so two plugins can load the same Haxe helper class without a name collision. That compile also checks that every registered markup callback returns `ServerMarkup` there, so the adapter hands WordPress only the lowerer's escaped markup, and a project module cannot replace the SDK's escaping code (project compiler macros are outside this guarantee, per ADR-012). Code in the package that reflaxe.php does not compile yet, and other plugin code that uses the package, are compile errors at the line that causes them. A hook callback cannot take a `ServerMarkup` parameter, because a PHP caller can pass any string. Checked by `scripts/scaffold/test-plugin-markup.py`, which `scripts/scaffold/test-production.sh` runs: two builds are byte-identical, the generated PHP matches goldens reviewed by hand, and its WordPress 7.0 lane runs two such plugins side by side and renders `the_title` with hostile input escaped in text, attribute, and URL positions. Limits: only `the_title` among the reviewed hooks takes a `ServerMarkup` result, a markup function with an `Array<String>` parameter (for `<for>`) does not pass the PHP quality gate yet, and `wphx dev` with a markup package is untested.
- **A static block built from a plugin project.** The plugin declares its block once, in the browser module `<package>.editor.Editor`:
  ```haxe
  StaticBlock.register(NoteAttributes, {
    name: "typed-news/note",
    title: "Typed note",
    category: BlockCategory.Text,
    edit: Note.edit,
    save: Note.save
  });
  ```
  Plain `wphx build` compiles it with Genes and writes `blocks/note/block.json` from the same declaration. It bundles `editor.js` with `@wordpress/scripts` and copies the official `editor.asset.php` unchanged. The plugin's generated PHP registers the block with `register_block_type` on `init`. A wrong attribute or view type, a missing title, or an invalid block name is a compile error at the line that causes it. Two builds of the same project are byte-identical, and undeclared environment such as `BROWSERSLIST` does not change the bundle. Limits: one block per plugin (static or dynamic), no stylesheets or view scripts yet, and `wphx dev` with an editor entry is untested. Checked by `scripts/scaffold/test-plugin-blocks.py`, which `scripts/scaffold/test-production.sh` runs. Its WordPress 7.0 lane checks the block registry and the editor script's dependencies and version. A Playwright run then inserts and publishes the block in the editor, reopens it as a valid block, and finds the saved markup on the public page.
- **A dynamic block rendered on the server by Haxe.** The editor entry declares the block with `DynamicBlock.register`, and `render` names a server HXX function in the markup package by its full path:
  ```haxe
  // src/typed/cards/editor/Editor.hx
  DynamicBlock.register(CardAttributes, {
    name: "typed-cards/card",
    title: "Typed card",
    category: BlockCategory.Widgets,
    edit: Card.edit,
    render: typed.cards.markup.CardView.render
  });

  // src/typed/cards/markup/CardView.hx
  public static function render(title:String, count:Int, highlighted:Bool):ServerMarkup {
    return <section class="typed-card" data-title={title}><h2>{title}</h2><p>{count} items</p></section>;
  }
  ```
  `wphx build` writes `block.json` and `editor.js` as for a static block, compiles the render function through reflaxe.php, and registers the block with a generated `render_callback`. The editor stores only the attributes, and WordPress renders the escaped markup on each page view. The generated callback checks each attribute's type (an `Int` must be a PHP int within Haxe's 32-bit range) and uses the `block.json` default for a missing one. For a value of another type it renders nothing and calls `_doing_it_wrong`, so a raw attribute value never reaches the page. A render function that does not return `ServerMarkup`, whose parameters differ from the attributes in type or order, that is renamed with `@:native`, or that is outside the markup package is a compile error at the line that causes it. Limits: one block per plugin; `String`, `Int` and `Bool` attributes only; no server-rendered preview in the editor; the render function gets no block context and does not call `get_block_wrapper_attributes()`, so the supports WordPress applies only there (an extra CSS class, colors, spacing, typography) do not reach the front end, while those it applies by filtering the rendered HTML (custom CSS, block visibility) do; `wphx dev` with a dynamic block is untested. Checked by `scripts/scaffold/test-plugin-dynamic-block.py`, which `scripts/scaffold/test-plugin-blocks.py` runs. In the blocks lane's WordPress 7.0 site it checks that WordPress registers the block as dynamic, that `render_block()` renders hostile attributes escaped and mistyped ones as nothing, and, with Playwright, that inserting the block with hostile attributes and then editing it in the editor changes the public page.
- **An installable plugin ZIP.** `wphx build` writes `dist/<slug>.zip`, an ordinary WordPress plugin ZIP. A site owner uploads it through Plugins > Add New Plugin > Upload Plugin, and the server needs no Haxe, Node or build tools. The ZIP holds one `<slug>/` folder with only what the plugin needs at run time: the main plugin file, `includes/`, the private runtime and, for a block, `blocks/`. Build state, Haxe source, tests and source maps stay out. Two builds give the same bytes. If a file that wphx does not own is already at that path, the build stops with `WPHX3306` and keeps the file. The plugin header carries `Update URI: false`, or the https address the declaration names with `updateUri`, so that, by WordPress.org's documented rule, a directory plugin with the same slug is not offered as an update that would replace it. Checked by `scripts/scaffold/test-plugin-rest.py`, which `scripts/scaffold/test-production.sh` runs. It installs the ZIP in WordPress 7.0 with `Plugin_Upgrader`, the way the upload screen does, once with PclZip and once with ZipArchive. It then activates the plugin, checks that WordPress's update check would send it to WordPress.org with `UpdateURI` `false`, calls its REST routes, deactivates and deletes it, and finds its files and routes gone. `scripts/scaffold/test-plugin-blocks.py` and `test-plugin-markup.py` check that the ZIP of a plugin with a block, and of one with a markup package, holds exactly the published plugin files; CI installs only the REST plugin's ZIP. Limits: no SBOM, license texts or third-party notices, checksums or provenance yet (`wordpresshx-sdk-101`), no `readme.txt` for the WordPress.org directory, and installing over an older version is not tested. [`packages/cli/README.md`](packages/cli/README.md#installable-plugin-zip) lists what the ZIP contains and why.
- **reflaxe.php**, the Haxe-to-PHP compiler, admits a deliberately small typed subset of Haxe and rejects the rest with a compile error at the source position. Every fix is checked by differential tests that run the same program on the Haxe interpreter and as generated PHP and compare the output (`compiler/reflaxe.php/scripts/test.sh`). [`compiler/reflaxe.php/README.md`](compiler/reflaxe.php/README.md) lists what is admitted.

The example plugin [`examples/first-vertical`](examples/first-vertical/README.md), Recipe Cards, uses the plugin capabilities above together: an action, a filter, a public and a capability-protected REST route, a dynamic block rendered by server HXX, and a settings page. `bash scripts/examples/test-first-vertical.sh` builds it with `wphx build`, installs its ZIP in WordPress 7.0 through the upload installer, and checks each part over HTTP: the routes for a visitor, a subscriber and an administrator, the title filter, and the settings page with its server HXX intro and a nonce-checked save. With Playwright it inserts the block, publishes, edits it, and checks the public page after each save. Then it removes the plugin. Limits: the block, the filter and the routes do not read the plugin's settings yet (`wordpresshx-sdk-plan.5.17`).

Not yet available: admin pages whose whole body is server HXX (a settings page has an HXX intro above the native form), top-level admin menus, settings fields other than text and checkbox, more than one block per plugin, and any release.

Claim records use the evidence terms `inventoried`, `typed`, `generated`, `runtime-tested`, and `production-supported`; no earlier term implies a later one. Vanilla `wp70-release`, opt-in `gutenberg-forward-23.4`, and any future WordPressHx provider result remain separate fields. See [ADR-001](docs/adr/001-product-and-repository-boundary.md) for the exact qualification and correction rules.

The intended build flow is:

```text
Haxe declarations and source
          |
          v
validated semantic build plan
          |
          +--> native PHP and templates
          +--> strict TS/TSX/JS and assets
          +--> WordPress metadata and packages
          |
          v
unmodified vanilla WordPress and Gutenberg
```

[ADR-006](docs/adr/006-semantic-plan-and-emitter-contract.md) now fixes the
versioned, canonical semantic-plan and staged-emitter boundary behind this
flow. Its passing contract fixture validates identity, exact-profile binding,
source spans, schema extensions, and complete artifact traceability; macro
collection and production emission remain dependency-gated implementation
work.

[ADR-007](docs/adr/007-generated-artifact-ownership.md) now defines the next
boundary: exact path-and-hash ownership, complete staging, manifest-last
publication, durable journal/backups, deterministic recovery, manifest-only
clean, and explicit ownership relinquishment. Its real-filesystem contract
fixture passes; the production SDK-041 Haxe/CLI owner and platform/runtime
claims remain separate work.

[ADR-016](docs/adr/016-project-and-cli-configuration.md) selects the
project-local `wphx` command and its one-command `wphx dev` loop. A small
generated bootstrap locates the Haxe site authority; an exact project lock,
deterministic effective-input graph, stable stages/diagnostics, canonical JSONL
events, compatible isolated Haxe server, last-good publication, and typed
WordPress/Next service contract keep watch mode reproducible. The contract
fixture passes, and SDK-043 now implements the bounded build/check/inspect/
clean/doctor command foundation with exact project discovery and fail-closed
publication. SDK-044 now implements and locally production-gate verifies the
real compile/watch core, isolated compiler lifecycle, last-good rebuilds, and
clean compiler shutdown, typed service supervision, and automatic WordPress
reload. External services now enter an SDK-owned process-tree boundary so
shutdown reaches their workers and watchers. On POSIX, a live sentinel owns the
process-group identity. The Windows implementation uses a narrow native helper
that allocates a private hidden console, creates the user process suspended,
assigns it to a kill-on-close Job Object, and resumes it only after ownership
exists. Its focused hosted Windows process-tree corpus passes normal, forced,
rapid-replacement, and abrupt-supervisor cleanup without killing an unrelated
process. This is process-ownership evidence, not a claim that Windows watcher
or generated-output durability is supported. Neither platform path forces the
Haxe parent to kill a stored, potentially reused PID. A generated
plugin now needs only its existing `WordPress.plugin()`
authority for `wphx dev` to derive, install, activate, and reload it in the
exact WordPress 7.0/MariaDB provider. Next.js remains an optional integration
boundary rather than a core dependency.

The product is not a WordPress fork, a replacement runtime, a generic CMS abstraction, or a proprietary site builder. The SDK and the separate full `wordpress-hx` port may share released generic compiler packages and public contracts, but neither project may import the other's unpublished implementation internals or merge its compatibility claims.

The longer-term architecture should compose with the maintainer's broader Haxe compiler and framework family through portable Haxe contracts, versioned semantic-plan/artifact schemas, immutable compiler packages, and independent evidence receipts. It must not acquire floating dependencies on sibling repositories merely to simulate that future integration.

## Product authority

The canonical planning source is [docs/product/wordpress-hx-sdk-product-requirements.md](docs/product/wordpress-hx-sdk-product-requirements.md). It defines the exact-profile MVP, architecture, feasibility gates, risk register, evidence contract, and bounded 90-day sequence.

Work is tracked in the repository's beads database:

```bash
bd prime
bd ready
bd show wordpresshx-sdk-000
```

The imported roadmap uses stable IDs matching the PRD (`SDK-000` through `SDK-111`), explicit ADR beads (`ADR-001` through `ADR-022`), and gate epics (`G0` through `G8`).

## Bootstrap check

The only repository-wide executable check at this stage validates the policy/layout skeleton and rejects direct dependencies on full-port internals:

```bash
bash scripts/check-repository.sh
bash scripts/ownership/test.sh
bash scripts/project-cli/test.sh
bash scripts/project-cli/test-production.sh
bash scripts/determinism/test-production.sh
bd lint
bd dep cycles
```

Compiler, profile, PHP, browser, WordPress, and package checks will be added by their dependency-gated beads; this bootstrap does not pretend those toolchains already exist.

## Local safety hooks

Install and verify the tracked hooks in every clone or worktree:

```bash
bash scripts/hooks/install.sh
bash scripts/hooks/test.sh
```

They pin Haxe Formatter 1.18.0 and Gitleaks 8.30.0, format staged Haxe, reject machine-local paths, scan staged changes, and scan complete reachable history before push. Synchronize Beads through `bash scripts/beads/push-safe.sh` so decoded issue state and history are scanned before the separate Dolt ref is published.

## Compiler direction

- PHP: continue the custom Reflaxe PHP compiler originating in `wordpresshx-port` as an independently structured generic package under `compiler/reflaxe.php` in this monorepo during 0.x. The SDK must not import the port's Core linker, original-path replacement machinery, or internal source paths. [ADR-004](docs/adr/004-generic-php-compiler-home.md) defines the boundary and later extraction triggers.
- Browser: use the sibling genes-ts project as the compiler authority. Any required change must be generalized in an isolated upstream worktree, protected by a non-WordPress regression fixture and the relevant full upstream suite, and submitted upstream before this repository pins it.

The browser-compiler selection baseline is the immutable genes-ts `v1.33.0`
release. SDK-031 preserves the historical `v1.36.3` strict-fixture evidence,
G2.5 preserves the `v1.38.0` typed-linked-carrier adoption, and the active
Gutenberg/browser package now pins `v1.41.4` with the generalized React/hook
foundation from upstream PR #74. Exact commits, trees, package digests,
upstream PR/CI, and clean replays are recorded in the
[browser compiler pin](docs/architecture/browser-compiler.md). These are
compiler-input and bounded fixture claims, not yet a complete WordPress browser
support claim.

SDK-032 now layers typed Haxe inline markup over that boundary for the exact
`wp70-release` React/Gutenberg profile. Its Haxe-only registration-proof page
exercises Button, Notice, hooks, state, context, DOM refs, mouse and keyboard
events, fragments, conditions, loops, and closed spreads, then verifies the
generated TSX, real React runtime, accessibility structure, visual bundle, and
source maps. SDK-033 adds exact dependency/asset/translation output, SDK-034
adds a real-Chromium browser trace CLI with exact esbuild composition and an
authenticated two-stage fallback, and SDK-035 proves the bounded strict/classic
Genes differential. Source correlation through the final official
`@wordpress/scripts` entry also passes; remaining G2 follow-ups stay separately
tracked, so G2 is not yet closed.

See [CONTRIBUTING.md](CONTRIBUTING.md) for the working agreement and [docs/](docs/) for the documentation map.

## Policies

- [Governance](GOVERNANCE.md)
- [Security](SECURITY.md)
- [Support](SUPPORT.md)
- [Contribution workflow](CONTRIBUTING.md)
- [Provisional licensing review packet](LICENSES/README.md)
- [Release status](docs/release/README.md)

No repository-wide license or public distribution grant exists. ADR-020 now has
a provenance-bound provisional GPL-2.0-or-later recommendation, generated-output
origin model, component inventory, and recorded publication blocker; it
remains proposed pending a named qualified reviewer, product-owner approval, and
SDK-002 artifact/notice proof. Run `python3 scripts/licenses/test-license-policy.py`
to verify that the license inventory matches the lock files.
