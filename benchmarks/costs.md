# What Recipe Cards costs, in Haxe and by hand

What does a site pay for a plugin that `wphx` built? This page compares the
built Recipe Cards with its [twin](README.md#the-twin), the same plugin
written by hand in PHP and JavaScript. The [density benchmark](README.md)
compares their source code. "Recipe Cards" here is the benchmark's own copy,
[`recipe-cards-haxe/`](recipe-cards-haxe), which stays as it is while the
[example plugin](../examples/first-vertical/README.md) may grow.

**Result: in this example the Haxe build costs more.** Its ZIP is 5 times as
large, it loads 12 PHP files against 8 on a page that does not use it, and
its editor script is larger. It makes the same
database queries, and neither plugin adds a script or a style to a public
page. Request times show no difference above
the noise of the measurement, about one millisecond. Its builds are much
slower, partly because they check more.

This is one small plugin on one WordPress version. A part of the cost is
fixed: each plugin that runs Haxe code in PHP carries its own copy of the
library code that it needs. So the ratios say little about a larger plugin,
and nothing about WordPressHx in general.

## The numbers

Measured on 2026-12-23, the times on 2026-12-22, on WordPress 7.0
(the `wp70-release` profile) with PHP
8.4.23, MariaDB and Apache from the images of
[`docker/images.lock.json`](../docker/images.lock.json), with `WP_DEBUG` off
and the PHP opcode cache on. The Haxe side is built with Haxe 4.3.7 and the
`wphx` of this repository, the twin with `@wordpress/scripts` 31.5.0, both on
Node 22.17.0. The first two tables do not depend on the
machine, except that peak memory can differ by about 1 KiB.

Since then `wphx` leaves the doc comments of Haxe's library and of
`wordpresshx.api` out of the plugin. The sizes on the Haxe side are not
measured again yet, so they are now too high.

| Size, bytes | Haxe | Twin |
| --- | ---: | ---: |
| ZIP that a site owner uploads | 49,652 | 9,768 |
| Installed | 138,708 | 17,531 |
| PHP | 120,133 in 35 files | 14,914 in 11 files |
| of it support code | 84,158 in 24 files | none |
| Editor JavaScript | 5,254 in 1 file | 1,506 in 2 files |
| Editor JavaScript, gzipped | 1,667 | 891 |
| JavaScript and CSS on public pages | none | none |

"Support code" is what no one wrote for this plugin: the part of Haxe's PHP
library and of `wordpresshx.api` that it uses, and the loader. The compiled
Haxe classes and the generated WordPress adapters are the rest.

| Work of one request | Haxe | Twin |
| --- | ---: | ---: |
| **Public page without the plugin's blocks** | | |
| The plugin's PHP files loaded | 12 (65,231 bytes) | 8 (12,064 bytes) |
| The plugin's classes and functions | 5 and 0 | 0 and 18 |
| Hook callbacks, WordPress's included | 871 | 867 |
| Database queries | 34 | 34 |
| Peak memory, KiB | 5,731 | 5,723 |
| Peak memory without an opcode cache, KiB | 9,509 | 9,269 |
| **Public page with both blocks** | | |
| The plugin's PHP files loaded | 21 (96,652 bytes) | 10 (14,240 bytes) |
| The plugin's classes and functions | 14 and 0 | 0 and 18 |
| Hook callbacks, WordPress's included | 871 | 867 |
| Database queries | 38 | 38 |
| Peak memory, KiB | 5,731 | 5,723 |
| Peak memory without an opcode cache, KiB | 9,509 | 9,269 |
| **REST read (`/latest`)** | | |
| The plugin's PHP files loaded | 18 (93,867 bytes) | 8 (12,064 bytes) |
| The plugin's classes and functions | 11 and 0 | 0 and 18 |
| Hook callbacks, WordPress's included | 886 | 882 |
| Database queries | 13 | 13 |
| Peak memory, KiB | 4,711 | 4,704 |
| Peak memory without an opcode cache, KiB | 8,547 | 8,237 |
| **Settings > Recipe Cards** | | |
| The plugin's PHP files loaded | 12 (65,030 bytes) | 8 (12,064 bytes) |
| The plugin's classes and functions | 5 and 0 | 0 and 18 |
| Hook callbacks, WordPress's included | 1,021 | 1,021 |
| Database queries | 29 | 29 |
| Peak memory, KiB | 6,148 | 6,140 |
| Peak memory without an opcode cache, KiB | 11,309 | 11,133 |

WordPress itself loads 482 PHP files and uses 5,699 KiB on the two public
pages without either plugin (9,206 KiB without an opcode cache).

Peak memory is the highest point of the whole request. On the public pages
WordPress reaches it outside the blocks, so it is the same with and without
them and does not show what the blocks use. With the opcode cache, PHP keeps
compiled code in memory that all requests share, which this number leaves out.

Until 2026-12-23 every request also loaded the markup classes, 16 files on the
page without the blocks. Now each one loads when a request first uses it. The
number of files fell by one to four on each request, and peak memory without an
opcode cache by about 9 KiB; with one it did not change.

Times are from one run of the `plugin-costs` job, before that change
([run 51232163940](https://github.com/fullofcaffeine/wordpresshx/actions/runs/51232163940)):
a GitHub-hosted `ubuntu-24.04` runner with 4 CPUs (AMD EPYC 9V74). Each page
was requested 200 times from each plugin, in random order.

| Time on the server, ms: median (middle half) | Haxe | Twin | Haxe minus twin, 95% interval | Twin minus itself, 95% interval |
| --- | ---: | ---: | ---: | ---: |
| Public page with both blocks | 45.2 (43.2 to 46.8) | 44.7 (43.0 to 46.3) | -0.36 to +1.05 | -0.98 to +0.24 |
| REST read (`/latest`) | 16.0 (15.5 to 16.5) | 15.9 (15.3 to 16.4) | -0.14 to +0.25 | -0.28 to +0.15 |
| Settings > Recipe Cards | 32.7 (31.8 to 33.9) | 32.6 (31.5 to 33.6) | -0.33 to +0.41 | -0.62 to +0.03 |
| Public page without the plugin's blocks | 43.4 (41.9 to 45.4) | 43.8 (41.8 to 45.2) | -0.97 to +0.22 | -1.20 to -0.03 |

The last column compares the twin with a second set of requests to the same
twin, so it shows what noise alone does: up to 1.2 ms on a public page. One of
its intervals leaves out zero although the code is the same, so the intervals
are somewhat too narrow. No
difference between the two plugins stands out from that. It does not prove
that they are equally fast: a difference below about a millisecond would not
show here. The intervals cover one run, not the variation between runs or
machines. The public pages took 43.0 and 42.9 ms without either plugin.

| Build time, seconds: median (lowest to highest) of 7 | Haxe | Twin |
| --- | ---: | ---: |
| Clean build, with the ZIP | 28.8 (28.3 to 28.9) | 1.5 (1.5 to 1.5) |
| of it checking the generated PHP | 18.3 (18.1 to 18.4) | none |
| After an edit of server code | 4.0 (3.8 to 5.6) | no build for `includes/` |
| After an edit of an edit view | 5.9 (5.5 to 6.9) | 0.1 (0.1 to 0.1) |

The two Haxe times after an edit are from a later run, on 2026-12-23, on a
runner with the same processor (AMD EPYC 9V74, 4 CPUs). It also timed the
`wphx` before it, which bundled the editor script again after every save, edit
by edit in turn: 5.8 (5.4 to 6.9) after an edit of server code, and 5.8 (5.4 to
6.9) after an edit of an edit view. So the server edit became 1.8 s faster, and
its median is below the budget of 5 s, but 2 of its 7 samples took 5.5 and 5.6 s:
in each, one stage that compiles Haxe took about 1.5 s longer, and it did so
before the change too (`wordpresshx-khj.3.2`).

Both runs took 7 samples; the script now takes 5 by default.

The two clean builds do not do the same work. `wphx build` also types all the
code and runs PHPStan and the WordPress Coding Standards on the PHP it wrote;
the twin's build only bundles two scripts. After an edit, the Haxe time ends
when `wphx dev` has published the plugin, and the twin's when
`wp-scripts start` has written the script.

## Why the Haxe build costs more

- **Support code**, most of it Haxe's PHP library, takes 31,751 of the ZIP's
  49,652 bytes; the twin has none. Its largest files are `Boot.php` (23,499
  bytes installed) and `Array_hx.php` (15,967). `wphx` ships only the files
  that the plugin's code reaches.
- **Every request loads code it may not need** (`wordpresshx-ef8e`). The
  `init` action and the `the_title` filter are Haxe methods, so each page
  loads their class and `Boot.php` (23,499 bytes), and that file loads Haxe's
  polyfills. The adapters are one class of 23,942 bytes, of which 10,933 are
  for REST routes. With the opcode cache, loading it takes about a
  microsecond, with or without the REST part, so it stays one class. Without
  the cache, the REST part costs 48 KiB of memory in each request.
- **A manifest that WordPress never reads** (`wordpresshx-x70p`) is 12,414
  bytes on the site, and 3,057 of the ZIP.
- **The editor script holds 2,771 bytes of the Genes runtime that it does not
  use** (`wordpresshx-0ua0`), about 850 of its 1,667 gzipped bytes.
- **Four more hook callbacks** on public pages and REST requests come from
  the settings: the Haxe build registers them on `init`, for every request,
  the twin on `admin_init`.
- **Builds** compile Haxe to PHP and to JavaScript, then run webpack and the
  PHP checks. After an edit of server code, `wphx dev` uses the last editor
  bundle again; of the 4.0 s, the typing stage, with the editor's and the
  markup's compiles, takes 3.1 s.

## Do both do the same?

For the four requests above and the other routes, yes: the script first
requires the same HTML or JSON from both, byte for byte, apart from the
plugin's folder name and the clock in an admin page
([How we know that both do the same](README.md#how-we-know-that-both-do-the-same)).
These differences remain, and they are in
the numbers:

| Only in the Haxe build | Only in the twin |
| --- | --- |
| Checks at run time that each value from WordPress, an option or a Haxe method has its declared type, with a report when it has not | `sanitize_text_field` on the footer, which removes tags |
| It refuses to run, with a message, on a PHP without mbstring or a site that is not UTF-8; the twin has neither limit | The core error code for a post that is not found |
| A SHA-256 check of its global polyfills on every request, and a check that another plugin's copy is compatible | The button's `variant`, and two size flags of the dish field |
| CSS class names and a placeholder in the edit views, and WordPress's `PlainText` for the dish, where the twin uses `TextControl` | |
| A guard against direct requests in every compiled file, and more header fields in the main file | The twin's two `render.php` files have no such guard |
| A text domain in the second block's `block.json`, so its title can be translated | |
| Uninstall reads the sites of a network 100 at a time | Uninstall reads all sites at once |
| A `save` function that keeps inner blocks, which these blocks do not have | Another icon and description for a block |
| One script for both blocks | One script for each block, so one more request in the editor |

The type checks are in `PrivateBridge.php`, which is larger than the twin's
whole PHP. They are part of what `wphx` gives, not waste, but a site pays for
them.

The twin is one developer's version, in seven PHP files. The one-file layout
would load fewer files.

## Repeat it

```sh
bash benchmarks/measure-costs.sh            # sizes, work per request, request times
bash benchmarks/measure-costs.sh --builds   # also build times
```

It needs Docker with Compose v2, Node 22.17.0 with npm 10.9.2, Lix with Haxe
4.3.7, PHP and Python 3. Take times only from a machine that does nothing
else. The `plugin-costs` job of
[`repository.yml`](../.github/workflows/repository.yml) runs the first
command when a pull request can change a number, and the second on `main`; its
log and its summary page show every table.

[`measure-costs.py`](measure-costs.py) installs both plugins in one site. A
must-use plugin makes one of them active for each request and counts the work
at the end of it. The counts must be equal in five requests in a row. Class
and function counts are the ones that PHP loaded from the plugin's folder;
closures and methods are not counted. "Without an opcode cache" compiles each
PHP file loaded after the must-use plugins again in the request.

The job fails when one of these numbers of the Haxe build passes its limit,
and names the files that make it up:

| Number | Now | Limit | Why it matters |
| --- | ---: | ---: | --- |
| ZIP, bytes | 49,652 | 54,000 | each install and update downloads it |
| Editor script, gzipped bytes | 1,667 | 1,810 | each load of the block editor needs it |
| PHP files loaded on a page without the blocks | 12 | 13 | every page of the site pays for them |
| PHP files loaded on a page with the blocks | 21 | 23 | the same, where the plugin is used |
| Database queries beyond the twin's, on any page | 0 | 0 | each one is work for the database on every request |

It also fails when the answers differ, for example when only one plugin adds a
script to a page. The plugin itself does not change, so a number moves only
when `wphx` or Genes writes something else. The limits on size and files leave
about a tenth of room for ordinary changes. Raise one in the change that needs
it, and lower it when a number falls. Times and memory have
no limit.

## What it does not show

- **Other plugins.** Recipe Cards has two blocks, six routes and two
  settings. How the cost grows with a plugin, or with several WordPressHx
  plugins on one site, is not measured.
- **Other versions and hosts.** Only WordPress 7.0 on PHP 8.4 with Apache.
  PHP 7.4, which the plugin also supports, is not measured.
- **Load.** Requests come one at a time, with a warm opcode cache and an
  almost empty database.
- **The editor in use.** The size of its script is measured, not how fast the
  editor starts or answers.
- **What the difference buys.** The compile-time checks are not in these
  numbers ([Why WordPressHx](../docs/why-wordpresshx.md)).
