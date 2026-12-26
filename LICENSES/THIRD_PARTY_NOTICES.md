# Third-party notices

WordPressHx is under GPL-2.0-or-later ([`LICENSE`](../LICENSE)). This page names
the work of others in this repository, with its notices, and the tools that the
build uses. It is not the notice file of a package: that must be made from the
files in the package.

## In this repository

### WordPress and Gutenberg

`packages/cli/project-api/wordpresshx/CoreHooks.hx` holds the one-line
descriptions and the parameter names of WordPress 7.0's hooks, from the comments
in its source. The catalogs in `generated/` hold names and facts from WordPress
7.0 and Gutenberg, with the exact place of each in the source.

- WordPress: Copyright 2011-2026 by the contributors, GPL-2.0-or-later. Full
  notice: [`wordpress-7.0-license.txt`](evidence/licenses/wordpress-7.0-license.txt).
- Gutenberg: Copyright 2016-2026 by the contributors, GPL-2.0-or-later; code
  contributed since 2021-04-15 also MPL-2.0. Full notice:
  [`gutenberg-23.4.0-LICENSE.md`](evidence/licenses/gutenberg-23.4.0-LICENSE.md).

### The first version of the PHP compiler

`compiler/reflaxe.php` began as code from `wordpresshx-port`, Copyright (c)
Marcelo Serpa and contributors, GPL-2.0-or-later. Its
[notice](../compiler/reflaxe.php/LICENSE.md) and the
[list of imported parts](../compiler/reflaxe.php/provenance.json) are in the
compiler's folder.

### Beads

The marked Beads sections in `.beads/hooks/`, `.beads/README.md` and the Beads
section of `AGENTS.md` come from [Beads](https://github.com/steveyegge/beads)
1.0.4, Copyright (c) 2025 Beads Contributors, MIT. Full notice:
[`beads-1.0.4-LICENSE`](evidence/licenses/beads-1.0.4-LICENSE).

## Used by the build, not in this repository

| Component | Use | Licence as found |
| --- | --- | --- |
| Haxe 4.3.7 | compiler and standard library | compiler GPL-2.0-or-later, library MIT. Parts of the library are compiled into a plugin: [`GENERATED_OUTPUT.md`](GENERATED_OUTPUT.md) |
| Genes | Haxe to JavaScript compiler | MIT; the archive of release 1.33.0 has no licence text |
| hxnodejs 10.0.0 | Node's API for `wphx` | MIT |
| `tink_hxx` 0.25.1, `tink_anon` 0.7.0 | HXX parser | **differs:** metadata MIT, licence text Unlicense |
| Lix 15.12.4 | Haxe package manager | **differs:** metadata MIT, licence text Unlicense |
| `tink_parse` 0.4.1, `tink_core` 2.1.1, `html-entities` 1.0.0, `helder.set` 0.3.1 | HXX parser and Genes dependencies | metadata MIT, **no licence text** |
| `tink_macro` 0.23.0 | HXX parser | MIT |
| reflaxe 4.0.0-beta | the framework that `reflaxe.php` is written with | MIT |
| Haxe Formatter 1.18.0, Gitleaks 8.30.0 | checks | MIT |
| Composer 2.10.2 and the ten packages of `tooling/php-quality` | checks of generated PHP | MIT, LGPL-3.0-or-later, BSD-3-Clause |
| `actions/checkout`, `krdlab/setup-haxe` | CI | MIT |
| Container images | tests | not examined; WordPressHx does not distribute them |

`components.json` has the exact versions and sources, and
`inventory/build-inputs.json` every npm, Composer and Haxe package in the lock
files.
