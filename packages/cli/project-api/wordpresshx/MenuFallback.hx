package wordpresshx;

/**
	What a menu location shows while no menu is assigned to it in
	Appearance > Menus, the third argument of `MenuLocations.of`; without one
	it shows nothing.
**/
enum MenuFallback {
	/** A list of the site's pages, as WordPress's `wp_page_menu()` writes it. */
	PageList;
}
