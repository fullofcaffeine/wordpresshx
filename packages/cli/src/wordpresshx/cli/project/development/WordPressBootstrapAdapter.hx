package wordpresshx.cli.project.development;

/** Private development-only WordPress installer and plugin activator. */
class WordPressBootstrapAdapter {
	/** The user name of the administrator that the installer creates. */
	public static inline final ADMIN_USER = "wordpresshx_admin";

	/**
		A PHP expression that is true once the WordPress image has finished
		putting the site in /var/www/html: the files that the installer and the
		developer plugin need exist, and wp-config.php ends with its last
		statement, the wp-settings.php require. The image copies WordPress first
		and then writes wp-config.php with awk, so that file exists, empty or
		partial, before it is complete. `pluginFile` is a PHP expression for the
		path of the plugin's main file. The compose health check and the
		bootstrap below both wait for this condition.
	**/
	public static function siteComplete(pluginFile:String):String {
		return "is_file('/var/www/html/wp-load.php') && is_file('/var/www/html/wp-settings.php') "
			+ "&& is_file('/var/www/html/wp-includes/version.php') && is_file('/var/www/html/wp-admin/includes/upgrade.php') "
			+ "&& is_file('/var/www/html/wp-admin/includes/plugin.php') "
			+ "&& is_file('/var/www/html/wp-content/mu-plugins/wordpresshx-dev-reload.php') && is_file("
			+ pluginFile
			+ ") && is_file('/var/www/html/wp-config.php') "
			+ "&& str_ends_with(rtrim((string) file_get_contents('/var/www/html/wp-config.php')), \"require_once ABSPATH . 'wp-settings.php';\")";
	}

	/**
		A PHP expression for the path of the main file `mainFile` (a PHP
		expression, such as `'typed-news.php'`) in the plugin copy that
		`/opt/wordpresshx/plugin/current` names (PluginGenerations). Before
		WordPress has served a request, `wp-content/plugins/<slug>` may not be
		linked yet, so the health check and the installer look there.
	**/
	public static function livePluginFile(mainFile:String):String {
		return "'" + PluginGenerations.CONTAINER_ROOT + "/' . rtrim((string) @file_get_contents('" + PluginGenerations.CONTAINER_ROOT + "/"
			+ PluginGenerations.POINTER + "'), \"\\n\") . '/' . " + mainFile;
	}

	public static function source():String {
		return [
			"<?php",
			"declare(strict_types=1);",
			"",
			"$wordpresshx_site_url = getenv('WPHX_INTERNAL_WORDPRESS_SITE_URL');",
			"$wordpresshx_site_title = getenv('WPHX_INTERNAL_WORDPRESS_SITE_TITLE');",
			"$wordpresshx_admin_password = getenv('WPHX_INTERNAL_WORDPRESS_ADMIN_PASSWORD');",
			"$wordpresshx_plugin = getenv('WPHX_INTERNAL_WORDPRESS_PLUGIN_ENTRY');",
			"if (!is_string($wordpresshx_site_url) || filter_var($wordpresshx_site_url, FILTER_VALIDATE_URL) === false",
			"	|| !is_string($wordpresshx_site_title) || $wordpresshx_site_title === ''",
			"	|| !is_string($wordpresshx_admin_password) || strlen($wordpresshx_admin_password) < 32",
			"	|| !is_string($wordpresshx_plugin) || preg_match('/^[a-z0-9]+(?:-[a-z0-9]+)*\\/[a-z0-9]+(?:-[a-z0-9]+)*\\.php$/D', $wordpresshx_plugin) !== 1) {",
			"	throw new RuntimeException('invalid private WordPressHx development bootstrap input');",
			"}",
			"",
			"$wordpresshx_url = parse_url($wordpresshx_site_url);",
			"if (!is_array($wordpresshx_url) || !isset($wordpresshx_url['host'], $wordpresshx_url['port'])) {",
			"	throw new RuntimeException('invalid private WordPressHx development site URL');",
			"}",
			"$_SERVER['HTTP_HOST'] = $wordpresshx_url['host'] . ':' . (string) $wordpresshx_url['port'];",
			"$_SERVER['HTTPS'] = 'off';",
			"$_SERVER['REQUEST_URI'] = '/';",
			"$_SERVER['SERVER_NAME'] = (string) $wordpresshx_url['host'];",
			"$_SERVER['SERVER_PORT'] = (string) $wordpresshx_url['port'];",
			"$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';",
			"",
			"$wordpresshx_deadline = microtime(true) + 120.0;",
			"while (true) {",
			"	if (" + siteComplete(livePluginFile("basename($wordpresshx_plugin)")) + ") {",
			"		break;",
			"	}",
			"	if (microtime(true) >= $wordpresshx_deadline) {",
			"		throw new RuntimeException('WordPress distribution did not become available');",
			"	}",
			"	usleep(100000);",
			"}",
			"",
			"define('WP_INSTALLING', true);",
			"require_once '/var/www/html/wp-load.php';",
			// Loading WordPress ran the reload mu-plugin, which links wp-content/plugins/<slug> to the live plugin copy.
			"$wordpresshx_main = realpath(WP_PLUGIN_DIR . '/' . $wordpresshx_plugin);",
			"if (!is_string($wordpresshx_main) || !str_starts_with($wordpresshx_main, '" + PluginGenerations.CONTAINER_ROOT + "/g-')) {",
			"	throw new RuntimeException('wp-content/plugins/' . dirname($wordpresshx_plugin) . ' of the site is not the plugin that wphx dev publishes; move that folder away');",
			"}",
			"require_once ABSPATH . 'wp-admin/includes/upgrade.php';",
			"require_once ABSPATH . 'wp-admin/includes/plugin.php';",
			"add_filter('pre_wp_mail', static function () { return true; });",
			"if (!is_blog_installed()) {",
			"	wp_install($wordpresshx_site_title, '" + ADMIN_USER + "', 'wordpresshx@example.invalid', false, '', $wordpresshx_admin_password);",
			"} else {",
			// The kept site: the printed password must log in, also after the developer changed it in wp-admin. When it
			// already does, the stored hash, and with it the browser's login cookie, stays as it was.
			"	$wordpresshx_admin = get_user_by('login', '" + ADMIN_USER + "');",
			"	if (!$wordpresshx_admin instanceof WP_User) {",
			"		throw new RuntimeException('the development administrator is missing from the installed site');",
			"	}",
			"	if (!wp_check_password($wordpresshx_admin_password, $wordpresshx_admin->user_pass, $wordpresshx_admin->ID)) {",
			"		wp_set_password($wordpresshx_admin_password, $wordpresshx_admin->ID);",
			"	}",
			"}",
			"update_option('home', $wordpresshx_site_url, false);",
			"update_option('siteurl', $wordpresshx_site_url, false);",
			"$wordpresshx_result = activate_plugin($wordpresshx_plugin, '', false, false);",
			"if (is_wp_error($wordpresshx_result)) {",
			"	throw new RuntimeException('generated plugin activation failed: ' . $wordpresshx_result->get_error_code());",
			"}",
			"if (!is_plugin_active($wordpresshx_plugin)) {",
			"	throw new RuntimeException('generated plugin was not active after activation');",
			"}",
			"fwrite(STDOUT, \"WORDPRESSHX_DEV_READY\\n\");",
			"fflush(STDOUT);",
			"while (true) { sleep(3600); }",
			""
		].join("\n");
	}
}
