package wordpresshx.cli.scaffold;

/**
	The files of `wphx new theme` that the author edits: a classic WordPress theme
	declared with `WordPress.theme`, with an `Index`, a `Single` and a `Page`
	template, a header with one menu location, a footer and a stylesheet.

	Each template's markup function is in the markup package, next to the
	record of the WordPress values it reads, so that a new author sees in one
	file what a template shows and what it reads.
**/
class ScaffoldTheme {
	/** The markup package's prelude: server HXX's types, typed links and translations. */
	static inline final MARKUP_IMPORTS = "// Imports for every module of the markup package: server HXX that reflaxe.php compiles to PHP.\n"
		+ "// A type imported here wins over a class of the same name in your theme.\n"
		+ "import wordpress.hx.hxx.*;\n"
		+ "import wordpress.hx.output.ValidatedUrl;\n"
		+ "import wordpresshx.I18n.*;\n";

	/** The theme's files below the project root: the markup package and the stylesheet. */
	public static function files(packageName:String):Array<ScaffoldFile> {
		final markup = "src/" + packageName.split(".").join("/") + "/markup/";
		return [
			new ScaffoldFile("assets/theme.css", STYLESHEET, Authored, Create),
			new ScaffoldFile(markup + "import.hx", MARKUP_IMPORTS, Authored, Create),
			new ScaffoldFile(markup + "SiteHeader.hx", siteHeader(packageName), Authored, Create),
			new ScaffoldFile(markup + "SiteFooter.hx", siteFooter(packageName), Authored, Create),
			new ScaffoldFile(markup + "Listing.hx", listing(packageName), Authored, Create),
			new ScaffoldFile(markup + "Article.hx", article(packageName), Authored, Create),
			new ScaffoldFile(markup + "PageView.hx", pageView(packageName), Authored, Create)
		];
	}

	/** The entry point: the theme's one declaration. */
	public static function site(packageName:String):String {
		return 'package $packageName;

import $packageName.markup.*;
import wordpresshx.WordPress;

/**
	The theme. From this declaration and the markup functions it names, wphx
	writes style.css, functions.php, header.php, footer.php, comments.php and
	one PHP template for each slot; WordPress\'s template hierarchy picks the
	template for each request.
**/
final class Site {
	public static final definition = WordPress.theme({
		stylesheet: "assets/theme.css",
		menus: [MenuLocations.of("primary", "Primary menu")],
		header: SiteHeader.render,
		footer: SiteFooter.render,
		templates: [
			Templates.of(Index, Listing.render),
			Templates.of(Single, Article.render),
			Templates.of(Page, PageView.render)
		]
	});
}
';
	}

	/** The scaffold's test: the declaration is a theme. */
	public static function test(packageName:String):String {
		return 'package $packageName;

final class SiteTest {
	public static function targetIsTyped():Void {
		final target:wordpresshx.WordPress.WordPressTarget = Site.definition.target;
		if (target != wordpresshx.WordPress.WordPressTarget.Theme) {
			throw new haxe.Exception("theme target differs");
		}
	}
}
';
	}

	static function siteHeader(packageName:String):String {
		return 'package $packageName.markup;

/** What the header reads from WordPress: the site\'s name, its front page and the menu of the primary location. */
typedef Masthead = {
	final name:String;
	final homeUrl:ValidatedUrl;
	final primary:TemplateTagHtml;
}

/** The site header, which header.php prints on every page, after the skip link. */
final class SiteHeader {
	public static function render(site:Masthead):ServerMarkup {
		return <header class="site-header">
			<p class="site-header__title"><a href={site.homeUrl} rel="home">{site.name}</a></p>
			{site.primary}
		</header>;
	}
}
';
	}

	static function siteFooter(packageName:String):String {
		return 'package $packageName.markup;

/** What the footer reads from WordPress: the site\'s name. */
typedef Colophon = {
	final name:String;
}

/** The site footer, which footer.php prints on every page, before wp_footer(). */
final class SiteFooter {
	public static function render(site:Colophon):ServerMarkup {
		return <footer class="site-footer">
			<p>{site.name}</p>
		</footer>;
	}
}
';
	}

	static function listing(packageName:String):String {
		return 'package $packageName.markup;

/** What index.php reads of each post of the Loop. */
typedef Summary = {
	final title:String;
	final link:ValidatedUrl;
	final date:String;
	final postClass:String;
}

/** What index.php reads of the request, after the Loop: the links to the other pages of posts. */
typedef Paged = {
	final pagination:TemplateTagHtml;
}

/**
	The posts of the Loop, for index.php, which WordPress uses for every
	request that no other template fits: the latest posts, archives, searches
	and the 404 page. `tr` makes its text translatable with the theme\'s text
	domain.
**/
final class Listing {
	public static function render(posts:Array<Summary>, request:Paged):ServerMarkup {
		return <section class="posts">
			<if {posts.length == 0}>
				<p>{tr("Nothing here yet.")}</p>
			<else>
				<for {post in posts}>
					<article class={"post-summary " + post.postClass}>
						<h2 class="post-summary__title"><a href={post.link}>{post.title}</a></h2>
						<p class="post-summary__date">{post.date}</p>
					</article>
				</for>
			</if>
			{request.pagination}
		</section>;
	}
}
';
	}

	static function article(packageName:String):String {
		return 'package $packageName.markup;

/** What single.php reads of the post. */
typedef Entry = {
	final title:String;
	final date:String;
	final content:PostContent;
	final postClass:String;
	final pageLinks:TemplateTagHtml;
	final comments:TemplateTagHtml;
}

/** One post, for single.php: its title, date and content, the links to its pages, and its comments. */
final class Article {
	public static function render(post:Entry):ServerMarkup {
		return <article class={"entry " + post.postClass}>
			<h1 class="entry__title">{post.title}</h1>
			<p class="entry__date">{post.date}</p>
			<div class="entry__content">{post.content}</div>
			{post.pageLinks}
			{post.comments}
		</article>;
	}
}
';
	}

	static function pageView(packageName:String):String {
		return 'package $packageName.markup;

/** What page.php reads of the page. */
typedef PageEntry = {
	final title:String;
	final content:PostContent;
	final postClass:String;
	final pageLinks:TemplateTagHtml;
}

/** One page, for page.php: its title and content, and the links to its pages. */
final class PageView {
	public static function render(post:PageEntry):ServerMarkup {
		return <article class={"page-entry " + post.postClass}>
			<h1 class="page-entry__title">{post.title}</h1>
			<div class="page-entry__content">{post.content}</div>
			{post.pageLinks}
		</article>;
	}
}
';
	}

	/** The theme's stylesheet, which wphx copies to css/theme.css and enqueues after style.css. */
	static inline final STYLESHEET = "/* The theme's styles. wphx copies this file into the theme as css/theme.css and loads it after style.css. */\n"
		+ "body {\n"
		+ "\tmargin: 0;\n"
		+ "\tbackground: #fff;\n"
		+ "\tcolor: #1d1d1f;\n"
		+ "\tfont-family: system-ui, sans-serif;\n"
		+ "\tline-height: 1.6;\n"
		+ "}\n\n"
		+ ".site-header,\n"
		+ ".site-main,\n"
		+ ".site-footer {\n"
		+ "\tbox-sizing: border-box;\n"
		+ "\tmargin: 0 auto;\n"
		+ "\tmax-width: 42rem;\n"
		+ "\tpadding: 1.5rem 1.25rem;\n"
		+ "}\n\n"
		+ ".site-header {\n"
		+ "\tborder-bottom: 1px solid #d0d0d5;\n"
		+ "}\n\n"
		+ ".site-header__title {\n"
		+ "\tfont-size: 1.5rem;\n"
		+ "\tmargin: 0;\n"
		+ "}\n\n"
		+ ".site-header .menu {\n"
		+ "\tdisplay: flex;\n"
		+ "\tflex-wrap: wrap;\n"
		+ "\tgap: 1rem;\n"
		+ "\tlist-style: none;\n"
		+ "\tmargin: 0.5rem 0 0;\n"
		+ "\tpadding: 0;\n"
		+ "}\n\n"
		+ "a {\n"
		+ "\tcolor: #0b4f8a;\n"
		+ "}\n\n"
		+ "a:focus-visible {\n"
		+ "\toutline: 3px solid #0b4f8a;\n"
		+ "\toutline-offset: 2px;\n"
		+ "}\n\n"
		+ "img {\n"
		+ "\theight: auto;\n"
		+ "\tmax-width: 100%;\n"
		+ "}\n\n"
		+ ".site-footer {\n"
		+ "\tborder-top: 1px solid #d0d0d5;\n"
		+ "\tfont-size: 0.9rem;\n"
		+ "}\n";
}
