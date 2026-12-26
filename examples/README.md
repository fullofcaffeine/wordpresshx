# Examples

Each example is an ordinary WordPress plugin written in typed Haxe and HXX and
installed from the native files its build generates. Start with Recipe Cards:
it is the plugin the [README](../README.md) and
[Why WordPressHx](../docs/why-wordpresshx.md) take their code from. All four
are built with `wphx build`.

Consumer-facing examples use public SDK paths and are installed and tested from
their generated native packages. Four focused examples are runnable today;
they are small capability proofs, not yet the complete Todo Studio flagship:

| Example | QA tier | What it proves | Start here |
| --- | --- | --- | --- |
| First vertical: Recipe Cards | Tier B: capability showcase | A plugin project written only in Haxe/HXX builds with `wphx build`, installs from its ZIP in WordPress 7.0, and works there: recipes as a post type with typed custom fields and a panel for them in the editor, a taxonomy, filters, public REST routes and one that writes, which the editor calls through typed code, a settings page, two dynamic blocks whose server HXX shows the stored recipes, and a static block. | [`first-vertical/README.md`](first-vertical/README.md) |
| Add Haxe to an existing plugin | Tier B: capability showcase | A plugin in PHP and JavaScript gets one part written in Haxe and stays one plugin: a site updates to it with an ordinary ZIP. The Haxe block calls the PHP functions, the PHP shortcode shows the price that Haxe code reduces through a hook, the hand-written JavaScript gives the Haxe block a style, and deleting the plugin deletes the options of both parts, checked in WordPress 7.0. | [`existing-plugin/README.md`](existing-plugin/README.md) |
| Editor sidebar | Tier B: capability showcase | A plugin whose `WordPress.plugin` declares one `Editor.sidebar` builds with `wphx build`, installs from its ZIP in WordPress 7.0, and its sidebar registers through Gutenberg's own plugin API, shows only on posts, works with the keyboard and the mouse, and shows its title in German for a German-speaking user. | [`editor-sidebar/README.md`](editor-sidebar/README.md) |
| Todo data-store lab | Tier B: capability showcase | A plugin that declares a typed store (`Editor.store`), a subscription (`Editor.onLoad`) and a sidebar builds with `wphx build` and installs from its ZIP; the store runs in WordPress's own `@wordpress/data` registry and drives the sidebar: tasks completed, a failed sync and its retry, checked in WordPress 7.0. `wphx test` runs its reducer's tests. | [`todo-data-store-lab/README.md`](todo-data-store-lab/README.md) |

<p>
  <img src="../docs/assets/editor-sidebar-panel.png" width="250" align="top" alt="The editor sidebar example in the WordPress block editor, titled Todo Studio readiness, with a review switch and a publishing pace.">
  &nbsp;
  <img src="../docs/assets/data-store-panel.png" width="250" align="top" alt="The data store example in the WordPress block editor: a task list with two of three tasks done, a review switch, a priority and a sync button.">
</p>

The sidebars of the third and the fourth example, in the WordPress 7.0 editor.

Hidden test-only APIs and unsupported capability demonstrations remain
forbidden. Each guide identifies what is production-shaped and what is still
deliberately deferred, so a compiler proof is not mistaken for a complete app.
The full documented command is the example's evidence owner; a build-only or
`--skip-wordpress` shortcut cannot support its WordPress or browser claim.

The planned production-evidence portfolio is led by the flagship Todo Studio
and includes a complete native Haxe-managed WordPress site, a subject-specific
landing page, an editorial blog, an open-source WooCommerce shop, a paid
consultation booking funnel, a native Gutenberg extension/block workbench, and
a community events atlas. None of these exists yet. A companion recipe catalog
is planned too: it maps each public stable SDK capability and modern
architecture lane to a smallest runnable example and an integrated
application—or records that capability as deferred.

Reusable typed WordPress/Gutenberg/provider/token/rendering contracts and the
payment-to-booking state machine belong in SDK packages; site-specific content
and art direction stay here. Each example is Haxe-only on the happy path and
exercises native PHP/server HXX plus the immutable Genes browser path as
applicable. NextJsHx is an optional adapter for examples that explicitly select
it, not a prerequisite for native WordPress examples.

The planned paid-booking example will use server-verified order state, request-scoped
eligibility, conflict-safe slots, explicit time-zone and retry behavior, and an
offline test payment method. It may not rely on a redirect, browser flag, live
credential, proprietary extension, or unreviewed booking provider. The
Gutenberg workbench must use the public typed block/editor surface and pass
real editor, serialization, preview, accessibility, update, and removal gates.

The exact native WordPress, block-theme, hybrid-island, admin-SPA, decoupled
SPA/PWA, headless SSR/SSG/ISR, BFF, dual-renderer, widget, multisite, and
event-driven coverage is defined in the
[`reference-application-architectures.md`](../docs/architecture/reference-application-architectures.md)
matrix. Its third-party plugin table is a dated research shortlist, not an
admission or support claim.

Design work follows the exact canonical Anthropic frontend-design reference
pinned in
[`haxe-first-site-authoring.md`](../docs/architecture/haxe-first-site-authoring.md#reference-site-design-evidence):
two-pass subject-grounded planning, one memorable signature, genericity review,
real copy, and screenshot-based responsive/accessibility critique. These
requirements are evidence gates, not permission to couple the compiler to an
example aesthetic.
