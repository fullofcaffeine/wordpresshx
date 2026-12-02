package wordpresshx.cli.project;

/** Who may call one REST route; WordPress requires every route to decide. */
enum PluginRoutePermission {
	/** Anyone may call the route: `'permission_callback' => '__return_true'`. */
	RoutePublic;

	/** Only users who have this capability, checked with `current_user_can()`. */
	RouteCapability(name:String);
}
