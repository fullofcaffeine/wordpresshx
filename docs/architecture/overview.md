# Direction and architecture

## Direction

This is the goal, not a current capability (epic `wordpresshx-khj`): a developer or an AI agent builds, checks and ships ordinary WordPress plugins, blocks, themes and complete sites using only typed Haxe and HXX, verified in real WordPress. Compile errors and machine-readable diagnostics should point at the source line, so that people and agents can fix a mistake before WordPress runs. [Why WordPressHx](../why-wordpresshx.md#6-direction) lists the planned work by task, including shorter declarations and typed WordPress API bindings (`wordpresshx-khj.1`).

The intended build flow:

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

The product is not a WordPress fork, a replacement runtime, a generic CMS abstraction, or a proprietary site builder. WordPressHx and the separate `wordpress-hx` port, a different project that ports WordPress Core itself to Haxe, may share released generic compiler packages and public contracts, but neither project may import the other's unpublished implementation internals or merge its compatibility claims. The longer-term architecture should compose with the maintainer's broader Haxe compiler and framework family through portable Haxe contracts, versioned schemas and immutable compiler packages, without floating dependencies on sibling repositories.

## Architecture decisions

- [ADR-006](../adr/006-semantic-plan-and-emitter-contract.md): the versioned semantic build plan and staged emitters behind the flow above. Its contract fixtures pass in CI (`scripts/semantic-plan/test.sh`, `scripts/semantic-collector/test.sh`).
- [ADR-007](../adr/007-generated-artifact-ownership.md): generated-file ownership. `wphx build` publishes a complete staged tree with a path-and-hash manifest written last and recovers from an interrupted publish; `wphx clean` removes only files whose bytes still match. Checked by `scripts/ownership/test.sh`.
- [ADR-016](../adr/016-project-and-cli-configuration.md): the project-local `wphx` command, its exact project lock, and the `wphx dev` loop: watched rebuilds that keep the last good build live when one fails, a managed Haxe compile server, development services and WordPress reload. `scripts/dev-loop/test-production.sh` checks the loop; `.github/workflows/windows-dev-loop.yml` checks only service process cleanup on Windows.

## Compiler direction

- PHP: continue the custom Reflaxe PHP compiler originating in `wordpresshx-port` as an independently structured generic package under `compiler/reflaxe.php` in this monorepo during 0.x. The SDK must not import the port's Core linker, original-path replacement machinery, or internal source paths. [ADR-004](../adr/004-generic-php-compiler-home.md) defines the boundary and later extraction triggers.
- Browser: use the sibling genes-ts project as the compiler authority. Any required change must be generalized in an isolated upstream worktree, protected by a non-WordPress regression fixture and the relevant full upstream suite, and submitted upstream before this repository pins it.

The browser-compiler selection baseline is the immutable genes-ts `v1.33.0`
release. SDK-031 preserves the historical `v1.36.3` strict-fixture evidence
and G2.5 the `v1.38.0` typed-linked-carrier adoption. Every Genes build in this
repository, the wphx CLI and the Gutenberg/browser package alike, now uses one
pin: the `compiler` entry of
[`packages/gutenberg/dependency-lock.json`](../../packages/gutenberg/dependency-lock.json).
The [browser compiler pin](browser-compiler.md) explains how
it is checked and how to move it. These are compiler-input and bounded fixture
claims, not yet a complete WordPress browser support claim.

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

See [CONTRIBUTING.md](../../CONTRIBUTING.md) for the working agreement and [the documentation map](../README.md).
