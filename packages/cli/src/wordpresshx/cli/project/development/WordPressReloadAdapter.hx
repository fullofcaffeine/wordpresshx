package wordpresshx.cli.project.development;

/** Private development-only WordPress bridge derived by the Haxe provider. */
class WordPressReloadAdapter {
	public final clientUrl:String;
	public final eventsUrl:String;

	public function new(clientUrl:String, eventsUrl:String) {
		this.clientUrl = clientUrl;
		this.eventsUrl = eventsUrl;
	}

	/**
		The mu-plugin. WordPress loads it on every request before plugins, so
		it first points `wp-content/plugins/<slug>`, a symbolic link in the
		container, at the plugin copy that `wphx dev` names in
		`/opt/wordpresshx/plugin/current` (PluginGenerations). It replaces the
		link with one rename, through a temporary name that starts with a dot,
		which WordPress skips when it lists plugins. Requests replace the link
		one at a time, under an exclusive `flock` of the dot-file
		`wp-content/plugins/.<slug>.lock`, and each reads `current` again
		while it holds the lock: `current` only moves forward, so a request
		that read an older name before the lock cannot point the link back to
		an older copy. Then it clears PHP's path
		cache, which would keep resolving the link to an older copy for up to
		two minutes, and sets `opcache.revalidate_path`: without it, opcache
		keeps serving the main file it compiled through the link from the
		older copy. Each request then resolves the link once and loads every
		plugin file from that one copy, through `__DIR__` and the path cache.
		On a kept site that an earlier wphx mounted the plugin into, the link
		first replaces the empty mount folder that Docker left there.
	**/
	public static function pluginSource():String {
		return [
			"<?php",
			"declare(strict_types=1);",
			"",
			"(static function (): void {",
			"if (!defined('ABSPATH')) {",
			"\texit;",
			"}",
			"",
			"$wordpresshx_plugin = getenv('WPHX_DEV_PLUGIN_ENTRY');",
			"if (is_string($wordpresshx_plugin) && preg_match('/^([a-z0-9]+(?:-[a-z0-9]+)*)\\/[a-z0-9]+(?:-[a-z0-9]+)*\\.php$/D', $wordpresshx_plugin, $wordpresshx_entry) === 1) {",
			"\t$wordpresshx_live = static function (): ?string {",
			"\t\t$name = @file_get_contents('" + PluginGenerations.CONTAINER_ROOT + "/" + PluginGenerations.POINTER + "');",
			"\t\treturn is_string($name) && preg_match('/^g-[0-9a-f]{16}\\n$/D', $name) === 1 ? '" + PluginGenerations.CONTAINER_ROOT +
			"/' . substr($name, 0, -1) : null;",
			"\t};",
			"\t$wordpresshx_link = WP_PLUGIN_DIR . '/' . $wordpresshx_entry[1];",
			"\t$wordpresshx_target = $wordpresshx_live();",
			"\tif ($wordpresshx_target !== null && @readlink($wordpresshx_link) !== $wordpresshx_target) {",
			// One flip at a time, each from a read of `current` made while it holds the lock, so that a request
			// which read an older name cannot point the link back after another request moved it on.
			"\t\t$wordpresshx_lock_file = WP_PLUGIN_DIR . '/.' . $wordpresshx_entry[1] . '.lock';",
			"\t\t@touch($wordpresshx_lock_file);",
			"\t\t$wordpresshx_lock = @fopen($wordpresshx_lock_file, 'r');",
			"\t\tif ($wordpresshx_lock !== false) {",
			"\t\t\tflock($wordpresshx_lock, LOCK_EX);",
			"\t\t}",
			"\t\t$wordpresshx_target = $wordpresshx_live();",
			"\t\tif ($wordpresshx_target !== null && @readlink($wordpresshx_link) !== $wordpresshx_target && is_dir($wordpresshx_target)) {",
			"\t\t\tif (!is_link($wordpresshx_link) && is_dir($wordpresshx_link)) {",
			"\t\t\t\t@rmdir($wordpresshx_link);",
			"\t\t\t}",
			"\t\t\t$wordpresshx_temporary = WP_PLUGIN_DIR . '/.' . $wordpresshx_entry[1] . '-' . bin2hex(random_bytes(8));",
			"\t\t\tif (@symlink($wordpresshx_target, $wordpresshx_temporary) && !@rename($wordpresshx_temporary, $wordpresshx_link)) {",
			"\t\t\t\t@unlink($wordpresshx_temporary);",
			"\t\t\t}",
			"\t\t}",
			"\t\tif ($wordpresshx_lock !== false) {",
			"\t\t\tflock($wordpresshx_lock, LOCK_UN);",
			"\t\t\tfclose($wordpresshx_lock);",
			"\t\t}",
			"\t}",
			"\tclearstatcache(true);",
			"\tini_set('opcache.revalidate_path', '1');",
			"}",
			"",
			"$wordpresshx_client = getenv('WPHX_DEV_RELOAD_CLIENT');",
			"$wordpresshx_events = getenv('WPHX_DEV_RELOAD_EVENTS');",
			"if (!is_string($wordpresshx_client) || $wordpresshx_client === '' || !is_string($wordpresshx_events) || $wordpresshx_events === '') {",
			"\treturn;",
			"}",
			"",
			"if (PHP_SAPI !== 'cli' && is_string($wordpresshx_plugin) && $wordpresshx_plugin !== '') {",
			"\tadd_action('plugins_loaded', static function () use ($wordpresshx_plugin): void {",
			"\t\t$wordpresshx_active = get_option('active_plugins', array());",
			"\t\tif (!is_array($wordpresshx_active) || !in_array($wordpresshx_plugin, $wordpresshx_active, true)) {",
			"\t\t\tstatus_header(503);",
			"\t\t\theader('Cache-Control: no-store');",
			"\t\t\theader('Content-Type: text/plain; charset=utf-8');",
			"\t\t\techo 'generated plugin is not active';",
			"\t\t\texit;",
			"\t\t}",
			"\t\tadd_action('send_headers', static function () use ($wordpresshx_plugin): void {",
			"\t\t\theader('X-WordPressHx-Plugin: ' . $wordpresshx_plugin);",
			"\t\t}, PHP_INT_MIN);",
			"\t}, PHP_INT_MIN);",
			"}",
			"",
			"$wordpresshx_render_reload = static function () use ($wordpresshx_client, $wordpresshx_events): void {",
			"\tprintf(",
			"\t\t'<script src=\"%s\" data-wordpresshx-reload-events=\"%s\" async></script>',",
			"\t\tesc_url($wordpresshx_client),",
			"\t\tesc_url($wordpresshx_events)",
			"\t);",
			"};",
			"",
			"add_action('wp_footer', $wordpresshx_render_reload, PHP_INT_MAX);",
			"add_action('admin_footer', $wordpresshx_render_reload, PHP_INT_MAX);",
			"add_action('login_footer', $wordpresshx_render_reload, PHP_INT_MAX);",
			"})();",
			""
		].join("\n");
	}
}
