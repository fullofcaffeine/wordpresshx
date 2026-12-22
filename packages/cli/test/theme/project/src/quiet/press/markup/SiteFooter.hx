package quiet.press.markup;

/** The site footer, which the generated `footer.php` prints before `wp_footer()`: the footer menu, or the pages while none is assigned. */
final class SiteFooter {
	public static function render(site:Colophon):ServerMarkup {
		return <footer class="site-footer">{site.footerMenu}<p>{tr('${site.name} is written in Haxe with WordPressHx.')}</p></footer>;
	}
}
