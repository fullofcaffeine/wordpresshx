package quiet.press.markup;

/** The site header, which the generated `header.php` prints after the skip link: the logo, the name and tagline, and the primary menu. */
final class SiteHeader {
	public static function render(site:Brand):ServerMarkup {
		return <header class="site-header">
			{site.customLogo}
			<p class="site-header__title"><a href={site.homeUrl} rel="home">{site.name}</a></p>
			<p class="site-header__tagline">{site.description}</p>
			{site.primary}
		</header>;
	}
}
