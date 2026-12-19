package wordpresshx;

/**
	What a menu location shows while no menu is assigned to it in
	Appearance > Menus, the `fallback` option of `MenuLocations.of`. Without
	one it shows nothing, which is wphx's default; `wp_nav_menu`'s own
	default is the page list.
**/
enum MenuFallback {
	/** A list of the site's pages, as WordPress's `wp_page_menu()` writes it, in a `<nav>` labelled with the location's description. */
	PageList;
}
