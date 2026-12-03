package wordpress.hx.compiler.php.profile;

import reflaxe.php.ir.PhpIdentifier;

/**
	Who may call a native REST route. WordPress 5.5+ reports a route without a
	`permission_callback` through `_doing_it_wrong`, so every route states one.
**/
enum WordPressRestPermission {
	/**
		Anyone may call the route. WordPress's documented choice for an
		intentionally public route: `'permission_callback' => '__return_true'`.
	**/
	PublicRoute;

	/** A public static adapter method `(\WP_REST_Request): bool`. **/
	PermissionMethod(method:PhpIdentifier);
}
