# Write a classic theme

In a hand-written theme, a misspelt template file, a missing escape or a menu that nothing shows fails silently. Here a misspelt template slot and a menu location that no record reads are compile errors, and server HXX escapes text for where it appears, so there is no escape to forget.

A project builds one plugin or one classic WordPress theme: a theme of PHP templates that WordPress's own template hierarchy picks. `wphx new theme` starts a theme as `wphx new plugin` starts a plugin. With `wphx` on your PATH, as the [quick start](quick-start.md) leaves it:

```bash
wphx new theme quiet-notes   # writes a new theme project in quiet-notes/
cd quiet-notes
wphx build                   # writes the theme and its ZIP, dist/quiet-notes.zip
npm test                     # runs the theme's Haxe tests with wphx test
```

Upload `dist/quiet-notes.zip` in Appearance > Themes > Add New Theme > Upload Theme, and activate it. The ZIP holds an ordinary classic theme: `style.css`, `functions.php`, `header.php`, `footer.php`, `comments.php`, `index.php`, `single.php`, `page.php`, the PHP classes of its markup and `third-party-licenses.txt`. The server needs no Haxe or Node. `wphx dev` builds a theme on each save, but starts no WordPress site for it yet.

**What you write.** `src/quiet/notes/Site.hx` declares the theme. Each function that it names is in the markup package, `src/quiet/notes/markup/`:

```haxe
WordPress.theme({
  stylesheet: "assets/theme.css", // hand-written CSS, which loads after style.css
  menus: [MenuLocations.of("primary", "Primary menu")],
  header: SiteHeader.render,
  footer: SiteFooter.render,
  templates: [
    Templates.of(Index, Listing.render),
    Templates.of(Single, Article.render),
    Templates.of(Page, PageView.render)
  ]
});
```

A template's function returns server HXX and takes a record whose fields name the WordPress values that it reads. wphx writes the PHP template, which reads exactly those values with WordPress's own template tags, inside WordPress's own Loop. [Classic themes](../packages/cli/README.md#classic-themes-wordpresstheme) describes the other slots (`Archive`, `FrontPage`, `Search`, `NotFound`), the values that each record can read, theme supports, the custom logo and featured images.

**What the compiler checks.** Here are `single.php` and `index.php` of a small theme, written by hand and in Haxe:

```php
// Before: single.php, written by hand. Each escape is remembered, and each value read by name.
get_header(); ?>
<main id="content" class="site-main">
<?php while ( have_posts() ) : the_post(); ?>
<article <?php post_class( 'entry' ); ?>>
  <h1 class="entry__title"><?php echo esc_html( get_the_title() ); ?></h1>
  <p class="entry__date"><a href="<?php echo esc_url( get_permalink() ); ?>"><?php echo esc_html( get_the_date() ); ?></a></p>
  <div class="entry__content"><?php the_content(); ?></div>
  <?php wp_link_pages(); ?>
  <?php comments_template(); ?>
</article>
<?php endwhile; ?>
</main>
<?php get_footer();
```

```haxe
// After: the slot, the record and the markup; wphx writes single.php, which calls the same template tags,
// and comments.php, which comments_template() loads.
WordPress.theme({templates: [Templates.of(Index, Listing.render), Templates.of(Single, Article.render)]});

typedef Entry = {
  final title:String;
  final link:ValidatedUrl;
  final date:String;
  final content:PostContent;
  final postClass:String; // post_class()
  final pageLinks:TemplateTagHtml; // wp_link_pages()
  final comments:TemplateTagHtml; // comments_template()
}

public static function render(post:Entry):ServerMarkup {
  return <article class={"entry " + post.postClass}>
    <h1 class="entry__title">{post.title}</h1>
    <p class="entry__date"><a href={post.link}>{post.date}</a></p>
    <div class="entry__content">{post.content}</div>
    {post.pageLinks}
    {post.comments}
  </article>;
}
```

The `index.php` half shows what a record without `content` gives. In a hand-written listing, whether the `the_content` filters run for each post depends on which template tags the file calls; here the record states what the template reads, and a record without `content` never runs those filters (other plugins' filters and core's lazy-loading counters) for the listed posts.

```php
// Before: index.php, written by hand.
get_header(); ?>
<main id="content" class="site-main"><section class="posts">
<?php if ( have_posts() ) : while ( have_posts() ) : the_post(); ?>
<article class="post-summary">
  <h2><a href="<?php echo esc_url( get_permalink() ); ?>"><?php echo esc_html( get_the_title() ); ?></a></h2>
  <p>No. <?php echo esc_html( (string) get_the_ID() ); ?>, <?php echo esc_html( get_the_date() ); ?></p>
</article>
<?php endwhile; else : ?>
<p>Nothing here yet.</p>
<?php endif; ?>
<?php the_posts_pagination(); ?>
</section></main>
<?php get_footer();
```

```haxe
// After: no `content` field, so the generated index.php reads id, title, link and date only, and after the
// Loop the request's pagination, the second record.
typedef Summary = {final id:Int; final title:String; final link:ValidatedUrl; final date:String;}

public static function render(posts:Array<Summary>, request:{final pagination:TemplateTagHtml;}):ServerMarkup {
  return <section class="posts">
    <if {posts.length == 0}><p>Nothing here yet.</p><else>
      <for {post in posts}><article class="post-summary">
        <h2><a href={post.link}>{post.title}</a></h2>
        <p>No. {post.id}, {post.date}</p>
      </article></for>
    </if>
    {request.pagination}
  </section>;
}
```

In the hand-written files, WordPress raises no error for a mistaken file name, value or escape. In Haxe:

- **Slots, not file names.** A template names its place in the hierarchy with a `TemplateSlot` constructor. WordPress silently ignores a misspelt `singel.php`; `Templates.of(Singel, ...)` is a compile error whose fix is "Rename `Singel` to `Single`".
- **Typed fields.** A misspelt field (`titel`), a field of another type (`content:String`), a value that the slot does not give (`pageLinks` in a list), and a featured image without the `PostThumbnails` support are compile errors at the field, each with its fix (the [`WPHX80xx` errors](../packages/cli/README.md#wphx8001)).
- **Checked links.** A post's `link` and the site's `homeUrl` are `ValidatedUrl` values. The generated PHP keeps a URL only when it passes the run-time rule of typed links, so a `post_link` filter that returns `javascript:alert(1)` or `//other.test/x` gives `href=""`. The hand-written `esc_url( get_permalink() )` keeps `//other.test/x`, a link to another host.
- **Escaping by position.** A title is written with `esc_html`. HTML that WordPress rendered, such as the content, the comments, a menu or the pagination, has its own types, `PostContent` and `TemplateTagHtml`, which only the generated PHP makes. Server HXX writes them as they are in element text, and refuses them in an attribute.
- **Menus that show.** A menu location that no record reads is a compile error, so each location that Appearance > Menus offers is shown somewhere.

**Keep a template in PHP.** While a theme moves to Haxe, a slot can keep a hand-written PHP file:

```haxe
templates: [
  Templates.of(Index, Listing.render),
  Templates.external(Single, "assets/templates/single.php")
]
```

**Not checked for escaping.** wphx copies the file as it is and checks only that it parses (`php -l`); what it prints is yours, as in any hand-written theme. The copy is the theme's `single.php`, which WordPress's hierarchy picks like any other template. The file reads WordPress values itself, with no typed record, and `php -l` runs with the `php` on your PATH, not against the theme's `Requires PHP: 7.4`. A hand-written template calls `get_header()` and `get_footer()` and writes `<main id="content">` itself, or the skip link goes nowhere. Start it with `<?php defined( 'ABSPATH' ) || exit; ?>`, the line that the generated templates have: without it, a request for the file's own URL ends in a PHP error. wphx does not add the line. In a file that starts with `declare` or `namespace`, write `defined( 'ABSPATH' ) || exit;` after those statements. The path names a `.php` file of UTF-8 text, not empty, in an asset root (`assets/` by default; `paths.assetRoots` in `wordpress-hx.json` lists them), from the project root and with the exact letter case of each name. A missing file (`WPHX8029`), a name in other letter case than on disk (`WPHX7064`), a path outside the project (`WPHX8030`) or outside the asset roots, a file that is not `.php` (`WPHX8028`), and a slot with both `Templates.of` and `Templates.external` (`WPHX8004`) are compile errors. wphx never writes or removes the file. The build copies it into `build/wordpress/quiet-notes/` and the ZIP, and the generated-file record names your file as the copy's source (`wphx inspect --why build/wordpress/quiet-notes/single.php`). A hand-written template may call `comments_template()`, so a theme with one also gets the generated `comments.php`.

**Translations.** A template translates its own text with `tr` and `trn`, as plugin code does. `{tr("Latest writing")}` writes `__( 'Latest writing', 'quiet-notes' )`: the text domain is the theme's slug, which `style.css` names as its `Text Domain`. A text can hold the `String` and `Int` values of a record, such as `tr('Results for ${request.searchQuery}')`. HTML and links, such as `content`, `pagination` and `link`, go in the markup next to the text; one inside a text is a compile error (`WPHX7865`). Server HXX escapes the translation, so a `<b>` in a translation shows as text. A sentence with a link in it is translated in parts, because markup inside a translation is not supported. The generated skip link, menu labels, comment count and "Comments are closed." are translatable too, and WordPress translates the theme's name and description from the same file; write those, and the menu descriptions, as plain text, not with `tr`. The theme does not call `load_theme_textdomain()`: WordPress 7.0 calls it for the active theme before it loads `functions.php`, and loads the theme's translations from `wp-content/languages/themes/`, where WordPress.org language packs put them, when a text is first translated. wphx puts no translation files in the theme and writes no `.pot` file: run `wp i18n make-pot` on the built theme. WordPress's own texts, such as the comment form's, come from WordPress's translation of the site language. The Slovenian check covers `tr`; `trn` is checked only in the PHP it compiles to (`_n` with the count), and the plural form only through the generated comment count.

**What is checked.** `scripts/scaffold/test-theme.py`, in the `haxe (scaffold-theme)` CI job, runs the four commands above as this page writes them. It installs the ZIP in WordPress 7.0 and checks that WordPress picks its `index.php`, `single.php` and `page.php` with no PHP notice, that Theme Check reports only the items under the limits below, and that axe-core finds nothing. It also builds Quiet Press (`packages/cli/test/theme`), a theme that fills all seven slots, and compares its pages with the same theme written by hand in PHP. For both themes it requests each generated PHP file by its own URL and requires an empty page. It runs `wp i18n make-pot` on Quiet Press and requires exactly the messages and translator comments written in the test. It then installs a hand-written Slovenian translation, switches the site to Slovenian, and checks the translated texts on four pages, a `<b>` in a translation shown as text, the comment count in the plural form that Slovenian uses for three, the theme's translated name, the same HTML as the hand-written theme, and no report of a translation loaded too early. Then it keeps the `single.php` of Quiet Press in hand-written PHP, and checks that WordPress picks the copied file for every post, that the file renders as written, and that the generated pages still equal the hand-written theme's. `packages/cli/scripts/test-project-api.py` checks each compile error.

**Limits.** Classic themes only: no block themes, `theme.json` or design tokens (`wordpresshx-sdk-084`). Seven slots: WordPress falls back to them for `home.php`, `category.php` and the other specific files. No widgets, custom header or background, theme hooks (`wordpresshx-c9v`), or slots for a plugin's post types (`wordpresshx-5uw`). A hand-written template is not checked for escaping. Theme Check reports three REQUIRED items (no `readme.txt`, no `screenshot.png`, and the `Update URI: false` header, which wphx writes on purpose) and one WARNING (no copyright notice). The WordPress.org directory needs these changed by hand (`wordpresshx-sdk-083.9`). Translations are tested in one language, Slovenian, from hand-written files. Only WordPress 7.0 on PHP 8.4 is tested. A theme and a plugin of one slug can be active together, but they share one text domain, so WordPress loads the translations of only one of them ([details](../packages/cli/README.md#a-plugin-and-a-theme-of-one-slug)). [Classic themes](../packages/cli/README.md#classic-themes-wordpresstheme) lists the rest.
