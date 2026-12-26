# Quick start

This builds the `wphx` command from a clone, builds the example plugin [Recipe Cards](../examples/first-vertical/README.md), and runs it in a local WordPress 7.0 site. You need Linux, macOS, or WSL 2 on Windows (CI runs these steps on Ubuntu 24.04; on macOS 15 it builds `wphx` and Recipe Cards, but does not run `npm test` or `wphx dev`; no check runs in WSL) with:

- Node 22.17 or later in the 22 line, 24.11 or later in the 24 line, or 26.1 or later in the 26 line (`^22.17.0 || ^24.11.0 || ^26.1.0`), with the npm it comes with. CI runs every job on 22.17.0 and these steps on 24.24.0 and 26.1.0 too, and checks that Recipe Cards builds to the same bytes on each. On another version, `wphx doctor` and `wphx build` print a warning and go on ([Node and npm versions](../packages/cli/README.md#node-and-npm-versions)).
- Lix and Haxe 4.3.7: `npm install --global lix@15.12.4`, then `lix install haxe 4.3.7 --global`. You do not need to install Neko: the build downloads it through Lix.
- PHP 8 on the command line, Python 3, curl and Git.
- Docker with Compose v2, for `wphx dev`.

How long it takes, from `git clone` to the `wphx dev` ready line, measured on 2026-12-09 on a 12-core Apple silicon Mac that other jobs kept busy (load averages from 14 to 57):

- about 100 s when the machine has built `wphx` before, so npm's cache and the Lix library store are warm, in a fresh clone with nothing installed;
- about 2 minutes (113 s) the first time, with an empty npm cache and no Haxe libraries;
- plus, on the first `wphx dev` on a machine, the download of the WordPress and MariaDB images (about 370 MB compressed), which these times do not include.

CI runs the same commands from a fresh checkout and fails if they take more than 300 s (see below); on its runners, which start with nothing cached and pull the images, they took 97 s when the check was added. The first run downloads:

- Neko 2.4.0, through Lix: Haxe's `haxelib` needs it, and `lix install haxe` does not download it;
- the Haxe libraries that `packages/cli`, `packages/gutenberg` and `packages/hxx` pin, through Lix;
- the part of the Gutenberg build tooling that a plugin build needs (the `dependencies` of `packages/gutenberg/build-tooling`, installed with `npm ci --omit=dev`): 1,506 npm packages, about 560 MB in `packages/gutenberg/build-tooling/node_modules`, nearly all of them pulled in by `@wordpress/scripts`. On the same Mac on 2026-12-10, `npm ci` installed them in about 16 s with a warm npm cache and 19 s with an empty one, while the first command compiles `wphx`; that whole command took 26 to 28 s with warm caches. The repository's own checks install the tooling's devDependencies too: 1,734 packages, about 1 GB;
- Composer 2.10.2 and the 10 Composer packages of the PHP quality tools, about 50 MB in `tooling/php-quality`;
- on the first `wphx dev`, the two Docker images.

```bash
git clone https://github.com/fullofcaffeine/wordpresshx.git
cd wordpresshx
npm --prefix packages/cli run build   # installs the pinned tools, writes packages/cli/build/wphx.js
(cd packages/cli && npm link)         # puts wphx on your PATH
cd examples/first-vertical
wphx build                            # writes the plugin ZIP, dist/recipe-cards.zip
npm test                              # runs the plugin's Haxe tests with wphx test
wphx dev                              # starts WordPress 7.0 with the plugin active
```

`npm test` runs `wphx test`, which runs the plugin's tests in `test/` on the Haxe interpreter; one of them checks that `Kitchen.convert(250)` gives 9 ounces. It prints one line per test and exits with status 5 if a test fails or does not compile. It needs no WordPress and no PHP.

`wphx dev` first builds the plugin again. Its PHP is the PHP `wphx build` just checked, so it prints `✓ format-and-static-check: reused the last passing PHP quality result (same generated PHP, policy, tools, PHP and wphx)` instead of running the PHP tools a second time ([Project commands](../packages/cli/README.md#project-commands) explains when wphx reuses that result). It then prints `✓ wordpress ready at http://127.0.0.1:8888/` (or the next free port) and, under it, the address of `wp-admin`, the user `wordpresshx_admin` and a password for this site. Open `/?rest_route=/recipe-cards/v1/convert/250` at that address: the plugin's REST route, written in Haxe, answers `{"grams":250,"ounces":9}`. Log in to try the Recipe card block in the editor and the page under Settings > Recipe cards; the check below loads that page as the administrator, but does not use the block under `wphx dev` yet. Press Ctrl-C to stop `wphx dev`. It stops the site and keeps it: the next `wphx dev` in this directory prints the same password and has the posts, uploads and settings you made. `wphx dev --fresh` deletes the site and installs a new one with a new password ([The development WordPress site](../packages/cli/README.md#the-development-wordpress-site) has the details, including how to delete a site).

A project runs the linked `wphx`: its npm package, `@wordpress-hx/cli`, is not published yet, so no `package.json` names it. `npm install <package>` works in a project, and a block's editor view can use the package ([npm packages in a project](../packages/cli/README.md#npm-packages-in-a-project)). [`packages/cli/README.md`](../packages/cli/README.md#build-wphx-from-this-checkout) explains the build command, and [Project commands](../packages/cli/README.md#project-commands) explains `wphx test`.

`bash scripts/examples/test-quick-start.sh` runs these commands without a terminal, in the `haxe (cli)` CI job: it builds and links `wphx`, builds Recipe Cards, runs `npm test` there and in a new plugin from `wphx new plugin`, adds a test that throws to that plugin and expects `wphx test` to fail with status 5, waits for `wphx dev` to print the ready line and the login, checks that its build reused the result of `wphx build`, checks the route's answer, logs in to `wp-admin` over HTTP with the printed password, loads Settings > Recipe cards as that administrator, stops `wphx dev` with Ctrl-C (SIGINT), and checks that the site's Docker containers and networks are gone and its volumes kept. It prints how long each README command took (for `wphx dev`, until the ready line) and fails when they add up to more than 300 s; the clone and its own extra checks are not counted. After it, the same CI job runs `packages/cli/scripts/test-wphx-test.py` for the other results of `wphx test` and `packages/cli/scripts/test-php-quality-reuse.py` for when a build reuses the PHP quality result. `scripts/scaffold/test-plugin-production.py` checks, on a new plugin, that a restart keeps a post, an upload and the password, and that `wphx dev --fresh` removes them.
