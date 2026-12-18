package wordpresshx._internal;

/**
	WordPress's `admin_url`, as the markup package calls it.

	`SettingsPage.url`, `PostTypes.listUrl` and `PostTypes.newUrl` write this
	call with the path of one admin screen of the plugin, and check its
	result at run time before markup writes it as a link
	(`wordpress.hx.output._internal.CheckedUrl`). Application code has no
	reason to call it. reflaxe.php emits the call as the root-qualified PHP
	function, which gives the absolute URL of the screen in the current
	site's admin, also on a site served from a subdirectory and on each site
	of a network.
**/
extern class AdminUrl {
	@:phpGlobalFunction("admin_url")
	public static function of(path:String):String;
}
