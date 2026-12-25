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

## Does an advisory block a release?

A high or critical advisory blocks a release when the affected code ships, or
when `wphx build` or `wphx dev` loads it. Any other one may stay with a written
reason and a review date (owner decision of 2026-12-25,
[ADR-019](../adr/019-security-and-unsafe-boundary-governance.md)).

**Three of the 17 accepted advisories block a release today**, one in
serialize-javascript and two in domutils. `wphx` loads both packages in every
build of an editor or block script, but never calls the affected functions.

| Package | Advisory | Ships | Loaded by `wphx build` or `wphx dev` | Blocks a release |
| --- | --- | --- | --- | --- |
| serialize-javascript 6.0.2 | GHSA-5c6j-r48x-rmvq | no | **yes**, not called | **yes** |
| domutils 3.2.2 | GHSA-42h4-gpjh-8xhf | no | **yes**, not called | **yes** |
| domutils 3.2.2 | GHSA-67qx-9g9r-35qr | no | **yes**, not called | **yes** |
| webpack-dev-middleware 5.3.4 | GHSA-g84c-rxfj-3j2c | no | no | no |
| adm-zip 0.5.18 | GHSA-7q85-xj36-vmfc | no | no | no |
| adm-zip 0.5.18 | GHSA-rcw4-f5rp-g42v | no | no | no |
| adm-zip 0.5.18 | GHSA-j5f4-cc29-5x44 | no | no | no |
| adm-zip 0.5.18 | GHSA-8238-w5pm-2374 | no | no | no |
| adm-zip 0.5.18 | GHSA-xcpc-8h2w-3j85 | no | no | no |
| markdown-it 12.3.2 | GHSA-r7fv-28h4-cvq7 | no | no | no |
| linkify-it 3.0.3 | GHSA-22p9-wv53-3rq4 | no | no | no |
| linkify-it 3.0.3 | GHSA-v245-v573-v5vm | no | no | no |
| zod 3.23.8, 3.25.76 | GHSA-mrhx-c7xc-m3w5 | no | no | no |
| basic-ftp 5.3.1 | GHSA-c475-qrg2-pj4r | no | no | no |
| extract-zip 2.0.1 | GHSA-jmr9-qjv8-65gv | no | no | no |
| extract-zip 2.0.1 | GHSA-7pqw-9j4j-h8q3 | no | no | no |
| parse5 7.3.0 | GHSA-wp8c-jm64-5g84 | no | no | no |

**Review date:** 2027-01-24, and before each release.

"Ships" means that the code is in a plugin, a theme, or the package of `wphx`.
That package has no npm dependencies today, and no package is published. The
build tools are installed on the machine of each person who builds `wphx` from
a clone. When a package of `wphx` brings them along, check this column again.

"Loaded" comes from the lock files, the code and a trace. `wphx build` and
`wphx dev` start the same two programs from these packages: `wp-scripts build`
for each script, and TypeScript for a project with `.ts` or `.tsx` files. The
trace of 2026-12-25 (Node 22.22.0) logged every module that `wp-scripts build`
loaded for a small editor script with the configuration of `wphx`.
`@wordpress/scripts` requires copy-webpack-plugin, which requires
serialize-javascript. It also requires cssnano, which requires svgo, css-select
and then domutils, also when there is no CSS. The trace counted no call of
`serialize()`, `removeSubsets()` or `getFeed()`.

To remove the block, either take fixed versions or let the owner change the
rule. serialize-javascript is fixed in 7.0.3 and domutils in 4.1.0. Both are
outside the ranges that copy-webpack-plugin (`^6.0.0`) and css-select
(`^3.0.1`) declare, so each needs an override and a test that the bundles stay
the same. domutils 4 is an ES module only. Nobody has tried either yet.

The other two lock files below are not part of `wphx`, so their advisories do
not block a release.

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

## Accepted high advisories

CI reads the tables below: `scripts/ci/check-advisories.py` accepts an
advisory only for the lock file in the heading and the package in its row. Each
reason describes that lock file's own use, so write a new one for another lock
file. Remove a row, or an advisory from it, when CI warns that npm no longer
reports it.

The build commands were traced on 2026-12-22 (Node 22.22.0) by logging every
module that `wp-scripts build` and `wp-scripts plugin-zip` load. Of the
packages then in the tables, `build` loads only serialize-javascript, and
`plugin-zip` loads only adm-zip. domutils was added later that day; `build`
loads it too (trace of 2026-12-25, above).

### `packages/gutenberg/build-tooling/package-lock.json`

Every package in this table is in the `--omit=dev` set, so it is installed on
the machine of each person who builds wphx. None of them is put in a plugin or
theme. All come from `@wordpress/scripts@31.5.0`. `wphx` runs only `wp-scripts
build`.

| Package | Path | High advisories | Why the vulnerable code is not reached |
| --- | --- | --- | --- |
| webpack-dev-middleware 5.3.4 | `@wordpress/scripts > webpack-dev-server` | GHSA-g84c-rxfj-3j2c | Part of the development server, which starts only for `wp-scripts start --hot`. Nothing here runs it. |
| adm-zip 0.5.18 | `@wordpress/scripts` | GHSA-7q85-xj36-vmfc, GHSA-rcw4-f5rp-g42v, GHSA-j5f4-cc29-5x44, GHSA-8238-w5pm-2374, GHSA-xcpc-8h2w-3j85 | Used only by `wp-scripts plugin-zip`; `wphx build` writes its own ZIP. The advisories concern reading untrusted archives. |
| serialize-javascript 6.0.2 | `@wordpress/scripts > copy-webpack-plugin` | GHSA-5c6j-r48x-rmvq | `wp-scripts build` loads it: copy-webpack-plugin requires it, and uses it only for the cache keys of a copy pattern that sets `transform.cache` or `transformAll`. The `@wordpress/scripts` configuration sets neither, so it is never called. |
| markdown-it 12.3.2 | `@wordpress/scripts > markdownlint-cli > markdownlint` | GHSA-r7fv-28h4-cvq7 | Used only by `wp-scripts lint-md-docs`. |
| linkify-it 3.0.3 | `… > markdownlint > markdown-it` | GHSA-22p9-wv53-3rq4, GHSA-v245-v573-v5vm | Same: Markdown linting only. |
| zod 3.23.8, 3.25.76 | `@wordpress/scripts > puppeteer-core > chromium-bidi`, and through `@wordpress/e2e-test-utils-playwright > lighthouse` | GHSA-mrhx-c7xc-m3w5 | Puppeteer and Lighthouse run only for `wp-scripts test-e2e` and Lighthouse checks; the repository drives browsers with Playwright directly. |
| basic-ftp 5.3.1 | `… > lighthouse > puppeteer-core > @puppeteer/browsers > proxy-agent > … > get-uri` | GHSA-c475-qrg2-pj4r | Same Puppeteer browser download path. |
| extract-zip 2.0.1 | `… > puppeteer-core > @puppeteer/browsers` | GHSA-jmr9-qjv8-65gv, GHSA-7pqw-9j4j-h8q3 | Same; no fixed release exists. |
| domutils 3.2.2 | `@wordpress/scripts > cssnano > … > svgo > css-select`, and through `@svgr/webpack` | GHSA-42h4-gpjh-8xhf, GHSA-67qx-9g9r-35qr | The second flaw is in `getFeed()`, which reads RSS and Atom feeds: css-select, the only package here that needs domutils, never calls it. The first is slow `removeSubsets()` on many nodes. Every `wp-scripts build` loads domutils, but svgo gives css-select its own adapter with its own `removeSubsets`, so the one in domutils is never called: a counter on it stayed at 0 while svgo and cssnano minified SVG with selectors, and counted a direct css-select call. The CSS is the project's own. No fixed 3.x release exists, and css-select 5 needs domutils 3. |
| parse5 7.3.0 | `@wordpress/scripts > jest-environment-jsdom > jsdom` | GHSA-wp8c-jm64-5g84 | The flaw is an uncaught exception on HTML with two low surrogates in a row. `wphx` never loads parse5: jsdom belongs to `wp-scripts test-unit-js`. In this repository, `verify-static-block-runtime.mjs` loads jsdom to parse a fixed empty page and the blocks that its own fixtures serialize; bad input there could only fail that test. |

The other high entries that `npm audit` counts are parents flagged through
these packages, such as `@wordpress/scripts`, webpack-dev-server, lighthouse,
puppeteer-core and jsdom. `@wordpress/scripts` 37.3.0 cleared the advisories
known on 2026-12-10, but it is outside the WordPress 7.0 profile. parse5 is
fixed only in 8.1.1; jsdom 26.1.0 needs parse5 7, and the newest
jest-environment-jsdom (30.5.2) still needs jsdom 26 (`wordpresshx-g8.16`).

### `packages/gutenberg/hxx-tooling/package-lock.json`

These packages run only in the repository's HXX and differential checks.
`wphx` does not install them.

| Package | Path | High advisories | Why the vulnerable code is not reached |
| --- | --- | --- | --- |
| parse5 7.3.0 | `jsdom` | GHSA-wp8c-jm64-5g84 | `verify-hxx.mjs` and `test/differential-runtime/run.mjs` give jsdom one fixed empty page each. React then builds the document with DOM calls, and any markup a library parses comes from the committed fixtures. Two low surrogates in a row could only fail the test. |

### `benchmarks/recipe-cards-php/package-lock.json`

The hand-written twin of Recipe Cards, a plain `wp-scripts` project that
nobody installs from here. `benchmarks/test-recipe-cards-php.sh` runs
`wp-scripts build` and `wp-scripts plugin-zip` on its committed files; its
`start` script runs `wp-scripts start` without `--hot`. On 2026-12-22 it took
the three `overrides` above, which removed its one critical advisory
(websocket-driver) and the minimatch ones; its build output and the files in
its ZIP stayed the same.

| Package | Path | High advisories | Why the vulnerable code is not reached |
| --- | --- | --- | --- |
| webpack-dev-middleware 5.3.4 | `@wordpress/scripts > webpack-dev-server` | GHSA-g84c-rxfj-3j2c | The twin's `start` script only watches files. The development server needs `--hot`, which no script passes. |
| adm-zip 0.5.18 | `@wordpress/scripts` | GHSA-7q85-xj36-vmfc, GHSA-rcw4-f5rp-g42v, GHSA-j5f4-cc29-5x44, GHSA-8238-w5pm-2374, GHSA-xcpc-8h2w-3j85 | The twin's `plugin-zip` runs it, but only to create an archive: a new `AdmZip()`, `addLocalFile` for the twin's own files, then `writeZip`. All five advisories need a crafted archive to be read or extracted. |
| serialize-javascript 6.0.2 | `@wordpress/scripts > copy-webpack-plugin` | GHSA-5c6j-r48x-rmvq | The build copies the twin's two `block.json` files with a plain `transform` function. copy-webpack-plugin serializes only for `transform.cache` or `transformAll`, which are not set; the trace shows the package loaded and never called. |
| markdown-it 12.3.2 | `@wordpress/scripts > markdownlint-cli > markdownlint` | GHSA-r7fv-28h4-cvq7 | Only `wp-scripts lint-md-docs` loads it, and the twin has no lint script. |
| linkify-it 3.0.3 | `… > markdownlint > markdown-it` | GHSA-22p9-wv53-3rq4, GHSA-v245-v573-v5vm | Loaded only by markdown-it, which the twin does not run. |
| zod 3.23.8, 3.25.76 | `@wordpress/scripts > puppeteer-core > chromium-bidi`, and through `lighthouse` | GHSA-mrhx-c7xc-m3w5 | Only browser tests load it. The twin has none of its own: the WordPress check that opens it in a browser uses the Playwright of `build-tooling`. |
| basic-ftp 5.3.1 | `… > @puppeteer/browsers > proxy-agent > … > get-uri` | GHSA-c475-qrg2-pj4r | It would list a directory of an FTP server while Puppeteer downloads a browser through a proxy script. The twin installs with `--ignore-scripts` and never starts Puppeteer. |
| extract-zip 2.0.1 | `… > puppeteer-core > @puppeteer/browsers` | GHSA-jmr9-qjv8-65gv, GHSA-7pqw-9j4j-h8q3 | It would unpack a browser that Puppeteer downloaded. The twin never downloads one. |
| domutils 3.2.2 | `@wordpress/scripts > cssnano > … > svgo > css-select`, and through `@svgr/webpack` | GHSA-42h4-gpjh-8xhf, GHSA-67qx-9g9r-35qr | Only minified CSS and imported SVG files reach svgo, and the twin has neither. css-select never calls `getFeed()`, the feed reader of the second advisory, and svgo gives css-select its own `removeSubsets`, so the one in domutils is never called (tested for `build-tooling` above). |
| parse5 7.3.0 | `@wordpress/scripts > jest-environment-jsdom > jsdom` | GHSA-wp8c-jm64-5g84 | Only `wp-scripts test-unit-js` loads jsdom, and the twin has no unit tests. |

## Checking it

The `security` CI job asks npm for today's advisories of every committed
`package-lock.json` and fails on a high or critical one that the tables above
do not accept. A pull request audits the lock files it changes, or all of them
when it changes this document. Every run on `main` audits all of them. Nothing
runs on a schedule, so while `main` is quiet a new advisory goes unnoticed.
The same check on your machine:

```bash
python3 scripts/ci/check-advisories.py
```

For an advisory that is not accepted, upgrade the package if the fix is small
and safe. Otherwise trace how the code is really used and add a row with that
reason, and a row in the table of [the release
rule](#does-an-advisory-block-a-release). The check does not know that rule: it
passes with an accepted advisory that blocks a release.

Do not run `npm audit fix`: it also moves packages that shape the bundles,
such as terser, and with `--force` it proposes `@wordpress/scripts` 35.0.0,
which is outside the profile and still not free of these advisories. To
upgrade one vulnerable package within its declared range, remove its entries
from `package-lock.json`, run `npm install --package-lock-only --ignore-scripts
--before=<a date at least 14 days ago>` with Node 22.17.0 and npm 10.9.2, and
check that the three examples still build to the same bytes.
