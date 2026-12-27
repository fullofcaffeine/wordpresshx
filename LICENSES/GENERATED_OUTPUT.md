# The licence of what `wphx` generates

WordPressHx is under GPL-2.0-or-later. That does not by itself put your plugin
or theme under it, and WordPressHx does not claim your code. This page says
where the parts of a built plugin or theme come from
([ADR-020](../docs/adr/020-licensing-and-generated-output.md)). It is not legal
advice.

## Who names the licence

You do, with `license` in `WordPress.plugin` or `WordPress.theme`. Without it,
the header says `License: GPL-2.0-or-later`, WordPress's own licence. `wphx`
writes the value into the plugin or theme header and into the `package.json` of
the REST client. It does not check that the licence fits what the plugin
contains. The WordPress.org directory takes only code, data and images whose
licence is compatible with the GPL.

## What a built plugin or theme contains

1. **Your work:** Haxe code, HXX, texts, stylesheets, images and settings. It
   stays yours.
2. **Text that WordPressHx adds:** adapters, helper classes and other generated
   structure, and the code of the REST client (`packages/cli/assets/`). It is
   part of WordPressHx, under GPL-2.0-or-later.
3. **Parts of Haxe's standard library**, which Haxe compiles into
   `private/wordpresshx/runtime/`, with its `_polyfills.php`. They are under the
   MIT licence
   ([text](evidence/licenses/haxe-4.3.7-LICENSE.txt)).
4. **Parts of Genes and webpack**, in a plugin with a script for the browser:
   Genes compiles the Haxe code to TypeScript, and webpack adds the code that
   loads the script's modules. Both are under the MIT licence.
5. **Work of others that you add**, such as npm packages. It keeps its own
   licence and notices.

`wphx` writes `third-party-licenses.txt` into the plugin or theme and its ZIP.
The file names your licence and has the licence text of each project in groups 2
to 4 whose code is in the files, and of each npm package in the scripts. The
licence of an image, a stylesheet or a hand-written template that you add is not
in it.

HXX is syntax that the compiler removes. No HXX parser is in the built files.

A compiler's licence does not reach its output only because the compiler wrote
it, but text that the compiler copies into the output can bring its licence
along. So the second group matters if you want a licence that is not compatible
with the GPL, or want the REST client in a program that is not free software.
WordPressHx gives no exception for that group today.

## What is missing

- If your licence is not the GPL and asks for its text or a copyright line in
  each copy, the ZIP does not have it: the file names only the licence.
- `private/wordpresshx/runtime-manifest.v2.json` lists the files of the private
  runtime with their licences. Nothing lists the other generated files by
  origin.

WordPressHx may publish a package only when each file in it has a known origin
and the package carries the licence texts and notices that apply.
