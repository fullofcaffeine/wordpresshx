package quiet.press.markup;

/** The site header, which the generated `header.php` prints after the skip link. */
final class SiteHeader {
	public static function render(site:Brand):ServerMarkup {
		return <header class="site-header">
			<p class="site-header__title"><a href={site.homeUrl} rel="home">{site.name}</a></p>
			<p class="site-header__tagline">{site.description}</p>
		</header>;
	}
}
