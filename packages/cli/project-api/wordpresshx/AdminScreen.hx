package wordpresshx;

/**
	A screen of WordPress's own admin that an admin notice may name in its
	`screens`, beside the plugin's settings pages, which it names by their
	settings classes. Write the constants there, such as
	`screens: [Dashboard, Plugins, GreetingSettings]`; they need no import.
	This type has its own module, so that importing `wordpresshx.WordPress`
	does not bring these names into every module that declares a plugin.
**/
enum abstract AdminScreen(String) to String {
	/** `dashboard`: the Dashboard, `wp-admin/index.php`. */
	final Dashboard = "dashboard";

	/** `plugins`: the Plugins screen, `wp-admin/plugins.php`. */
	final Plugins = "plugins";
}
