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

The part is two folders down, in `includes/offers/`. In `corner-shop/offers/`,
WordPress could take the part's file for the main file of the plugin after an
upload.

## Before you do this in your plugin

**Your header speaks for the part too.** WordPress reads only your main file. The
part needs WordPress 7.0 and PHP 7.4, so `Requires at least` and `Requires PHP`
in your header must say at least that, and older sites no longer get your
updates. The part also needs the PHP extension mbstring and a site in UTF-8. On
a site without them it does not start, tells the administrators why, and leaves
the rest of your plugin alone.

**The part takes names.** They come from the project id in
[`wordpress-hx.json`](haxe/wordpress-hx.json), here `corner-shop`:

| What | Name |
| --- | --- |
| PHP namespace | `Corner\Shop` |
| Options, post types and their fields | `corner_shop_…`, `_corner_shop_…` |
| Settings page and option group | `corner-shop` |
| Blocks and script handles | `corner-shop/…`, `wphx-corner-shop-…` |
| Text domain | `corner-shop` |

When your plugin uses one of them already, give the project another id, such as
`corner-shop-offers`. This matters most for the option group: when two forms
share one, WordPress empties the options of the other form each time one of them
is saved. The cost of another id is another text domain: the translations of
WordPress.org are only for the one that is your plugin's slug.

**Your release job builds the part.** Git ignores it, so a release made from the
repository alone stops with a PHP error. Run `package.sh` in a clean checkout,
after `wphx check` and `wphx test`. For the directory of WordPress.org, link the
Haxe source in your `readme.txt`: its
[guidelines](https://developer.wordpress.org/plugins/wordpress-org/detailed-plugin-guidelines/)
want the source of generated code to be public.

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
- The PHP that is written by hand is for a single site. On a network, do the
  deactivation and the uninstall for each site, as the `uninstall.php` of the
  part does.
- For a release, change the version in `corner-shop.php` twice: in the header and
  in `CORNER_SHOP_VERSION`. The second one starts the part after the update.
- `Offers.reduce` asks the database once for each price. That is fine for a few
  prices on a page, not for a list of hundreds.

## Check it

From the repository root, with Docker:

~~~bash
npm --prefix packages/cli run build
python3 scripts/examples/test-existing-plugin.py packages/cli/build/wphx.js
~~~

The check builds the ZIP and compares its files with the sources. In WordPress
7.0 it installs version 3.3.0 without the Haxe part, changes a price, updates to
3.4.0, and reads the prices from the shortcode and from the block before and
after an offer is published. It then saves the setting, chooses the block style
in the editor with Chromium, and deletes the plugin: no option of either part is
left. At the end it installs and activates 3.4.0 as on a new site.
