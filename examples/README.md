# Examples

Each example is an ordinary WordPress plugin written in typed Haxe and HXX and
installed from the native files its build generates. Start with Recipe Cards:
it is the only one built with `wphx build`, and the plugin the [README](../README.md) and
[Why WordPressHx](../docs/why-wordpresshx.md) take their code from.

Consumer-facing examples use public SDK paths and are installed and tested from
their generated native packages. Three focused examples are runnable today;
they are small capability proofs, not yet the complete Todo Studio flagship:

| Example | QA tier | What it proves | Start here |
| --- | --- | --- | --- |
| First vertical: Recipe Cards | Tier B: capability showcase | A plugin project written only in Haxe/HXX builds with `wphx build`, installs from its ZIP in WordPress 7.0, and works there: an action, a filter, a public and a capability-protected REST route, a settings page, and a dynamic block inserted and edited in the editor and rendered by server HXX. | [`first-vertical/README.md`](first-vertical/README.md) |
| Editor sidebar | Tier B: capability showcase | A block editor sidebar written in Haxe/HXX (`editor-sidebar/src/`) registers through Gutenberg's own plugin API, shows only on posts, and works in WordPress 7.0 with the keyboard and the mouse. A package script builds it (`packages/gutenberg/scripts/test-editor-plugin.sh`), not `wphx build`, which cannot build an editor sidebar yet. | [`editor-sidebar/README.md`](editor-sidebar/README.md) |
| Todo data-store lab | Tier B: capability showcase | A Haxe store checked at compile time (`todo-data-store-lab/src/`) runs in WordPress's own `@wordpress/data` registry and drives an HXX sidebar: tasks completed, a failed sync and its retry, checked in WordPress 7.0. A package script builds it (`packages/gutenberg/scripts/test-data-store.sh`), not `wphx build`, which cannot build it yet. | [`todo-data-store-lab/README.md`](todo-data-store-lab/README.md) |

Hidden test-only APIs and unsupported capability demonstrations remain
forbidden. Each guide identifies what is production-shaped and what is still
deliberately deferred, so a compiler proof is not mistaken for a complete app.
The full documented command is the example's evidence owner; a build-only or
`--skip-wordpress` shortcut cannot support its WordPress or browser claim.

The planned production-evidence portfolio is led by the flagship Todo Studio
and includes a complete native Haxe-managed WordPress site, a subject-specific
landing page, an editorial blog, an open-source WooCommerce shop, a paid
consultation booking funnel, a native Gutenberg extension/block workbench, and
a community events atlas. A companion recipe catalog maps each public stable
SDK capability and modern architecture lane to a smallest runnable example and
an integrated application—or records that capability as deferred.

Reusable typed WordPress/Gutenberg/provider/token/rendering contracts and the
payment-to-booking state machine belong in SDK packages; site-specific content
and art direction stay here. Each example is Haxe-only on the happy path and
exercises native PHP/server HXX plus the immutable Genes browser path as
applicable. NextJsHx is an optional adapter for examples that explicitly select
it, not a prerequisite for native WordPress examples.

The paid-booking example uses server-verified order state, request-scoped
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
