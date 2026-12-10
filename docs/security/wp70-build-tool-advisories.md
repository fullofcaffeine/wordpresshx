# WordPress 7.0 build-tool advisories

The `wp70-release` browser build remains usable for trusted, repository-owned
Haxe projects, but its private Node toolchain is not vulnerability-free. The
installed packages are build inputs only: WordPressHx does not put
`node_modules` in a plugin or theme, does not start a development server, and
does not accept untrusted source or configuration in that build workspace.

This distinction matters because an audit finding describes code that exists
in the dependency graph, not necessarily code that executes in our command.
`@wordpress/scripts` includes linting, testing, ZIP packaging,
development-server and production-build commands. WordPressHx runs only two of
them, against Haxe-generated TSX and SDK-owned configuration: `wp-scripts
build` (in `wphx build` and the repository checks) and `wp-scripts start
--no-watch` (a one-shot development bundle in the repository checks, without
the development server).

## One lock, two install sets

`packages/gutenberg/build-tooling` holds the one npm graph for the WordPress
7.0 build. Its `package.json` splits it in two:

- `dependencies`: what `wphx build` runs, `@wordpress/scripts@31.5.0` and the
  webpack, Babel and dependency-extraction packages it uses. `npm --prefix
  packages/cli run build` installs only these, with `npm ci --omit=dev`,
  through `packages/gutenberg/scripts/install-build-tooling.sh`. That script
  installs again whenever `package-lock.json` changed since the last completed
  install, so an existing checkout picks up a lock with fixed advisories on
  its next build.
- `devDependencies`: what only the repository's checks use, such as the exact
  WordPress 7.0 provider packages whose types the strict TSX checks compile
  against. The checks install the complete graph with
  `bash packages/gutenberg/scripts/install-build-tooling.sh --full`. A plain
  `npm ci` writes no install marker, so the next `wphx` build would replace it
  with the `dependencies` set.

Every `@wordpress/*` package in the lock has exactly the WordPress 7.0 version
(`packages/gutenberg/scripts/verify-editor-profile.py` checks this). Webpack
loads most WordPress packages from WordPress itself; a package it bundles
instead must be under `dependencies`, or `wphx build` fails with an error that
names the package (`packages/gutenberg/scripts/test-missing-build-package.sh`).

## Current decision (2026-12-10)

`@wordpress/scripts` stays at 31.5.0, the version the `wp70-release` profile
pins. `31.5.1`, npm's `wp-7.0` tag, changes only the patch versions of the
`@wordpress/*` tool packages and removes none of the advisories below. A fresh
lock of a later version still has some: 35.0.0 has 1 critical and 7 high,
37.0.0 has 1 high (serialize-javascript), and 37.3.0, the current release,
has none.
Those versions belong to a later WordPress release and would change the editor
bundles.

`npm audit`, 2026-12-10 (counts are affected package nodes, so one advisory
can count more than once):

| Graph | Critical | High | Moderate | Low |
| --- | ---: | ---: | ---: | ---: |
| Before: `build-tooling` | 4 | 42 | 60 | 1 |
| Before: `editor-tooling` (now merged) | 5 | 42 | 82 | 2 |
| After: complete graph | 0 | 17 | 94 | 2 |
| After: `--omit=dev` set that `wphx build` installs | 0 | 17 | 68 | 2 |

The fixes:

- Upgrades within the ranges the packages already declare, with no manifest
  change: cross-spawn 7.1.2, proxy-addr 2.0.8, seroval 1.8.2, shell-quote
  1.12.0, axios, body-parser, brace-expansion, browserslist, compression,
  fast-uri, follow-redirects, http-proxy-middleware, ip-address, joi, js-yaml,
  launch-editor, nanoid, node-forge, source-map-js, svgo and ws.
- Three `overrides`, each the same API as the version it replaces:
  - `websocket-driver` 0.8.3 for sockjs, which asks for `^0.7.4`. 0.8 keeps
    the driver API and only stops accepting the obsolete draft-75/76 handshakes
    unless a caller opts in. Only the development server loads it.
  - `minimatch` 3.1.5 for markdownlint-cli (asks for `~3.0.5`), a minor version
    in the same major.
  - `minimatch` 9.0.9 for `@typescript-eslint/typescript-estree` (asks for
    exactly 9.0.3), a patch version.
- Each upgraded package takes the newest release that was at least 14 days old
  (`npm install --package-lock-only --before=2026-11-26`), except two whose
  fixed releases are newer. Both were checked before use:
  - `websocket-driver` 0.8.3: published by its only maintainer, as 0.7.x and
    0.8.0 were; the npm tarball equals the `0.8.3` tag of
    `faye/websocket-driver-node`; the changes from 0.8.0 are the buffering and
    closed-socket fixes its advisories describe; no install scripts and no new
    dependencies. Its `websocket-extensions` 0.3.0 passed the same check.
  - `cross-spawn` 7.1.2: same publisher and checks against the `v7.1.2` tag of
    `moxystudio/node-cross-spawn`; the changes from 7.0.6 are the Windows
    `cmd.exe` escaping fixes; same three dependencies; no install scripts.
- Installs use `--ignore-scripts`, so no dependency lifecycle script runs.

## Remaining high advisories

All nine come from `@wordpress/scripts@31.5.0`, and all would be cleared by
`@wordpress/scripts` 37.3.0 or later, which is outside the WordPress 7.0
profile. None of the vulnerable code paths runs in how WordPressHx uses the
tooling; serialize-javascript is the only one of these packages that
`wp-scripts build` even loads.

| Package | Path | High advisories | Why the vulnerable code is not reached |
| --- | --- | --- | --- |
| webpack-dev-server 4.15.2 | `@wordpress/scripts` | its own are moderate; high through webpack-dev-middleware | Starts only for `wp-scripts start --hot`. Nothing here runs it. |
| webpack-dev-middleware 5.3.4 | `@wordpress/scripts > webpack-dev-server` | GHSA-g84c-rxfj-3j2c | Part of the development server. |
| adm-zip 0.5.18 | `@wordpress/scripts` | GHSA-7q85-xj36-vmfc, GHSA-rcw4-f5rp-g42v, GHSA-j5f4-cc29-5x44, GHSA-8238-w5pm-2374, GHSA-xcpc-8h2w-3j85 | Used only by `wp-scripts plugin-zip`; `wphx build` writes its own ZIP. The advisories concern extracting untrusted archives. |
| serialize-javascript 6.0.2 | `@wordpress/scripts > copy-webpack-plugin` | GHSA-5c6j-r48x-rmvq | `wp-scripts build` loads it: copy-webpack-plugin is part of the build and requires it. It only builds cache keys from our own configuration, and only when the plugin copies a `src/**/block.json`. A wphx bundle never contains such a file (wphx fails a bundle with any file beyond the script, its asset file, source map and dependency report). |
| markdown-it 12.3.2 | `@wordpress/scripts > markdownlint-cli > markdownlint` | GHSA-r7fv-28h4-cvq7 | Used only by `wp-scripts lint-md-docs`. |
| linkify-it 3.0.3 | `… > markdownlint > markdown-it` | GHSA-22p9-wv53-3rq4, GHSA-v245-v573-v5vm | Same: Markdown linting only. |
| zod 3.23.8, 3.25.76 | `@wordpress/scripts > puppeteer-core > chromium-bidi`, and through `@wordpress/e2e-test-utils-playwright > lighthouse` | GHSA-mrhx-c7xc-m3w5 | Puppeteer and Lighthouse run only for `wp-scripts test-e2e` and Lighthouse checks; the repository drives browsers with Playwright directly. |
| basic-ftp 5.3.1 | `… > lighthouse > puppeteer-core > @puppeteer/browsers > proxy-agent > … > get-uri` | GHSA-c475-qrg2-pj4r | Same Puppeteer browser download path. |
| extract-zip 2.0.1 | `… > puppeteer-core > @puppeteer/browsers` | GHSA-jmr9-qjv8-65gv, GHSA-7pqw-9j4j-h8q3 | Same; no fixed release exists. |

The other eight high entries in the counts are parents flagged through these
packages (`@wordpress/scripts`, lighthouse, puppeteer-core, chromium-bidi,
`@puppeteer/browsers`, proxy-agent, pac-proxy-agent, get-uri).

`benchmarks/recipe-cards-php` keeps its own lock on purpose, as a plain
`wp-scripts` project; applying the same upgrades there is
`wordpresshx-lst`.

## Checking it

Ask npm for today's advisories of the exact lock:

```bash
npm --prefix packages/gutenberg/build-tooling audit --json
npm --prefix packages/gutenberg/build-tooling audit --omit=dev --json
```

An advisory that disappears needs no action. A new critical, a new high
outside the table, or a severity increase needs a fresh review of this
decision.

Do not run `npm audit fix`: it also moves packages that shape the bundles,
such as terser, and with `--force` it proposes `@wordpress/scripts` 35.0.0,
which is outside the profile and still not free of these advisories. To
upgrade one vulnerable package within its declared range, remove its entries
from `package-lock.json`, run `npm install --package-lock-only --ignore-scripts
--before=<a date at least 14 days ago>` with Node 22.17.0 and npm 10.9.2, and
check that the three examples still build to the same bytes.
