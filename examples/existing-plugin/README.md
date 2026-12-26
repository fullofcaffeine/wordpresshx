# Add Haxe to an existing plugin

Corner Shop is a small plugin in PHP and JavaScript: it stores the prices of a
shop and shows them with a shortcode. This example adds one part to it that is
written in Haxe, the weekly offers, and leaves the rest of the plugin as it is.

It answers one practical question: **can a team that has a plugin write its
next feature in Haxe, without a rewrite and without a second plugin?** The
result is one ZIP, and a site updates to it like to any other version.

**QA tier: Tier B, capability showcase.** The check below installs the plugin
without the Haxe part in WordPress 7.0, puts the version with it in its place,
and uses both parts together.

## The two parts

| Folder | What it is |
| --- | --- |
| [`corner-shop/`](corner-shop/) | The plugin itself, written by hand: [`corner-shop.php`](corner-shop/corner-shop.php), [`uninstall.php`](corner-shop/uninstall.php) and [`assets/editor.js`](corner-shop/assets/editor.js). |
| [`haxe/`](haxe/) | The wphx project of the weekly offers: a post type with typed fields and a panel for them in the editor, a dynamic block, and a setting. |
| `corner-shop/includes/offers/` | What `package.sh` builds from `haxe/`. Git ignores it. |

The Haxe project has its own folder, so that its `package.json` and
`wordpress-hx.json` do not meet those of the plugin.

They work together in both directions:

- **Haxe calls PHP.** The block shows each price as the shop writes it, with
  the plugin's own functions. [`CornerShop.hx`](haxe/src/corner/shop/CornerShop.hx)
  declares them, and `externPhp` in [`Site.hx`](haxe/src/corner/shop/Site.hx)
  names the PHP file, so wphx stops the build when one of them is gone
  ([Functions of WordPress and of other plugins](../../packages/cli/README.md#functions-of-wordpress-and-of-other-plugins)).
- **PHP calls Haxe.** The plugin's own hook `corner_shop_price` runs
  [`Offers.reduce`](haxe/src/corner/shop/Offers.hx), so the shortcode, which is
  still PHP, shows the reduced price.
- **JavaScript too.** `assets/editor.js` gives the Haxe block a block style.

## What the hand-written plugin does for the part

A build of wphx is a complete plugin. Inside another plugin, WordPress does not
see it, so [`corner-shop.php`](corner-shop/corner-shop.php) does three things:

1. It loads the part with `require_once`.
2. It passes on the activation and the deactivation. WordPress tells no plugin
   about an update, so a version number in an option starts the part after an
   update also. Without this, the addresses of the offers give "Page not
   found" until someone saves Settings > Permalinks.
3. Its [`uninstall.php`](corner-shop/uninstall.php) loads the part's
   `uninstall.php`, which deletes the options of the part.

The part is two folders down, in `includes/offers/`. WordPress looks for plugin
headers one folder down, and would find a second plugin in `corner-shop/offers/`.

## Build it

From this folder, with `wphx` on your `PATH`
([how to build `wphx`](../../packages/cli/README.md#build-wphx-from-this-checkout)):

~~~bash
(cd haxe && wphx check && wphx test)
bash package.sh
~~~

`package.sh` writes `corner-shop.zip`, which holds the hand-written files as
they are and the built part. Install it through Plugins > Add New Plugin >
Upload Plugin.

## Limits

- `wphx dev` runs the Haxe project alone in its WordPress site, without the
  hand-written plugin around it. The part calls that plugin's functions, so
  build and install the ZIP to see both parts work together.
- wphx checks that the PHP functions exist, not what they take and return.
- Do not load the same built part twice on one site, for example from this
  plugin and as a plugin of its own: PHP stops at the second definition of its
  classes.
- Change the version in `corner-shop.php` in three places for a release: the
  header, the version of `editor.js`, and the check on `init`.

## Check it

From the repository root, with Docker:

~~~bash
npm --prefix packages/cli run build
python3 scripts/examples/test-existing-plugin.py packages/cli/build/wphx.js
~~~

The check builds the ZIP and compares its files with the sources. In WordPress
7.0 it installs version 3.3.0 without the Haxe part, updates it to 3.4.0, and
reads the prices from the shortcode and from the block before and after an
offer is published. It then saves the setting, chooses the block style in the
editor with Chromium, and deletes the plugin: no option of either part is left.
