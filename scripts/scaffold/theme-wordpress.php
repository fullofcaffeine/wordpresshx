<?php
/**
 * The WordPress side of scripts/scaffold/test-theme.py, run with the PHP of
 * the site's container. Each mode prints one JSON object.
 *
 *   serve                      serve the site as http://wordpress-mysql, the
 *                              name the Playwright container reaches it by
 *   install <zip> <extractor> [replace]
 *                              install a theme ZIP as Appearance > Themes >
 *                              Add New Theme > Upload Theme does
 *                              (Theme_Upgrader), with ZipArchive or PclZip;
 *                              with "replace", over the installed theme of
 *                              the same folder, as that screen's "Replace
 *                              installed with uploaded" does, which keeps the
 *                              theme's settings (theme mods)
 *   activate <stylesheet>      switch to the theme as Appearance > Themes does
 *   seed                       write the posts, pages and comment the test reads
 *   front posts                show the latest posts on the front page
 *   front page <front> <posts> show the page <front> on the front page, and
 *                              the latest posts on the page <posts>
 *   delete <stylesheet>        delete the theme as Appearance > Themes does
 *   decorate <post> <page>     give both themes a menu "Main" (the front page,
 *                              the page <page> and the post <post>) at the
 *                              primary location and a custom logo, and give
 *                              the post <post> a featured image, as
 *                              Appearance > Menus, Customize and the editor do
 *   registered                 the menu locations and theme supports that the
 *                              active theme registered on after_setup_theme
 *   themecheck <stylesheet>    run the Theme Check plugin, copied unactivated
 *                              to wp-content/plugins/theme-check, against the
 *                              theme, as its own `wp theme-check run` does
 *   escurl <file>              what esc_url() writes for each URL of the file,
 *                              one per line as "u" and its hex, and the results
 *                              as hex, since a URL may not be valid UTF-8
 *   language <locale>|default  set the site language (the WPLANG option), as
 *                              Settings > General does; "default" sets English
 *                              (United States), the empty value
 *   plugin <file>              activate a plugin as the Plugins screen does
 *   requirement                the active theme, its menus and admin notices, and
 *                              the message and status with which the theme stops
 *                              a page, or null
 *   header <stylesheet>        the theme's name and description as
 *                              Appearance > Themes shows them, translated into
 *                              the site language
 */

declare(strict_types=1);

if ($argc < 2) {
	fwrite(STDERR, "usage: theme-wordpress.php serve|install|activate|seed|front|decorate|registered|delete|themecheck|language|header|requirement|escurl|plugin ...\n");
	exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpress-mysql';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpress-mysql';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';
require_once ABSPATH . 'wp-admin/includes/file.php';
require_once ABSPATH . 'wp-admin/includes/misc.php';
require_once ABSPATH . 'wp-admin/includes/theme.php';
require_once ABSPATH . 'wp-admin/includes/class-wp-upgrader.php';

if ($argv[1] === 'requirement') {
	wp_set_current_user(1);
	ob_start();
	do_action('all_admin_notices');
	$notices = (string) ob_get_clean();
	add_filter(
		'wp_die_handler',
		static function (): callable {
			return static function ($message, $title, $args): void {
				throw new RuntimeException((string) $message, (int) $args['response']);
			};
		}
	);
	$stopped = null;
	try {
		apply_filters('template_include', get_index_template());
	} catch (RuntimeException $stop) {
		$stopped = $stop;
	}
	echo wp_json_encode(
		array(
			'stylesheet' => get_option('stylesheet'),
			'menus' => array_keys(get_registered_nav_menus()),
			'notices' => $notices,
			'stopped' => $stopped === null ? null : $stopped->getMessage(),
			'status' => $stopped === null ? null : $stopped->getCode(),
		),
		JSON_UNESCAPED_SLASHES
	), "\n";
	exit(0);
}

/** The files of an installed theme, relative to its folder, sorted. */
function wphx_theme_files(string $stylesheet): array
{
	$root = get_theme_root() . '/' . $stylesheet;
	if (!is_dir($root)) {
		return array();
	}
	$files = array();
	$iterator = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS));
	foreach ($iterator as $file) {
		$files[] = substr($file->getPathname(), strlen($root) + 1);
	}
	sort($files, SORT_STRING);
	return $files;
}

function wphx_print(array $value): void
{
	echo wp_json_encode($value, JSON_UNESCAPED_SLASHES), "\n";
}

$mode = $argv[1];

if ($mode === 'serve') {
	update_option('home', 'http://wordpress-mysql', false);
	update_option('siteurl', 'http://wordpress-mysql', false);
	wphx_print(array('home' => get_option('home')));
	exit(0);
}

if ($mode === 'escurl') {
	$written = array();
	foreach (file($argv[2], FILE_IGNORE_NEW_LINES) as $line) {
		$written[] = bin2hex(esc_url((string) hex2bin(substr($line, 1))));
	}
	wphx_print(array('written' => $written));
	exit(0);
}

if ($mode === 'install') {
	// The upload screen runs as an administrator; the upgrader writes as the web server user.
	wp_set_current_user(1);
	if ($argv[3] === 'pclzip') {
		add_filter('unzip_file_use_ziparchive', '__return_false');
	}
	WP_Filesystem();
	$upgrader = new Theme_Upgrader(new Automatic_Upgrader_Skin());
	ob_start();
	$result = $upgrader->install($argv[2], array('overwrite_package' => ($argv[4] ?? '') === 'replace'));
	$output = (string) ob_get_clean();
	$installed = $upgrader->theme_info();
	wphx_print(
		array(
			'result' => $result === true,
			'error' => is_wp_error($result) ? $result->get_error_code() : null,
			'stylesheet' => $installed instanceof WP_Theme ? $installed->get_stylesheet() : null,
			'files' => $installed instanceof WP_Theme ? wphx_theme_files($installed->get_stylesheet()) : array(),
			'outputBytes' => strlen(trim(wp_strip_all_tags($output))),
		)
	);
	exit(0);
}

if ($mode === 'plugin') {
	require_once ABSPATH . 'wp-admin/includes/plugin.php';
	$activated = activate_plugin($argv[2]);
	wphx_print(array('error' => is_wp_error($activated) ? $activated->get_error_code() : null, 'active' => is_plugin_active($argv[2])));
	exit(0);
}

if ($mode === 'activate') {
	$theme = wp_get_theme($argv[2]);
	ob_start();
	switch_theme($argv[2]);
	$output = (string) ob_get_clean();
	$errors = $theme->errors();
	wphx_print(
		array(
			'stylesheet' => get_stylesheet(),
			'template' => get_template(),
			'errors' => $errors instanceof WP_Error ? $errors->get_error_codes() : null,
			'outputBytes' => strlen($output),
			'name' => $theme->get('Name'),
			'description' => $theme->get('Description'),
			'version' => $theme->get('Version'),
			'author' => $theme->get('Author'),
			'textDomain' => $theme->get('TextDomain'),
			'requiresWP' => $theme->get('RequiresWP'),
			'requiresPHP' => $theme->get('RequiresPHP'),
			'updateUri' => $theme->get('UpdateURI'),
		)
	);
	exit(0);
}

if ($mode === 'seed') {
	// The posts are written as stored data, without the filters that would clean a title for a user without
	// unfiltered_html, so that the theme meets a title with a <script> element as other code could store it.
	kses_remove_filters();
	// Only the posts below: the install's "Hello world!" post would be the newest of the lists.
	foreach (get_posts(array('post_type' => 'post', 'post_status' => 'any', 'numberposts' => -1, 'fields' => 'ids')) as $existing) {
		wp_delete_post((int) $existing, true);
	}
	// Two posts a page, so that the lists of four posts have a second page and their pagination.
	update_option('posts_per_page', 2);
	update_option('show_on_front', 'posts');
	update_option('blogdescription', 'Notes & essays');
	update_option('default_comment_status', 'open');
	// Avatars, as WordPress shows them by default; the observer mu-plugin points them at a local image, so that the
	// browser checks run without the network.
	update_option('show_avatars', 1);
	update_option('thread_comments', 1);
	$ids = array();
	foreach (
		array(
			array('Hello & welcome', '<!-- wp:paragraph --><p>First paragraph, with <em>emphasis</em>.</p><!-- /wp:paragraph --><!-- wp:image --><figure class="wp-block-image"><img src="/wp-includes/images/w-logo-blue.png" alt="The WordPress logo" width="80" height="80"/></figure><!-- /wp:image -->', '2026-01-02 10:00:00', 'post'),
			array("It's \"quoted\"", '<!-- wp:paragraph --><p>Quotes become curly in the title.</p><!-- /wp:paragraph -->', '2026-01-03 10:00:00', 'post'),
			array('<script>alert(1)</script> loud', '<!-- wp:paragraph --><p>A title with a script element.</p><!-- /wp:paragraph -->', '2026-01-04 10:00:00', 'post'),
			array('Two pages', '<!-- wp:paragraph --><p>Page one.</p><!-- /wp:paragraph --><!--nextpage--><!-- wp:paragraph --><p>Page two.</p><!-- /wp:paragraph -->', '2026-01-05 10:00:00', 'post'),
			array('About', '<!-- wp:paragraph --><p>A page, which this theme shows with page.php.</p><!-- /wp:paragraph -->', '2026-01-06 10:00:00', 'page'),
			array('A book', '<!-- wp:paragraph --><p>A post of another post type.</p><!-- /wp:paragraph -->', '2026-01-07 10:00:00', 'wphx_book'),
			array('Blog', '', '2026-01-08 10:00:00', 'page'),
		) as $post
	) {
		$id = wp_insert_post(
			array(
				'post_title' => $post[0],
				'post_content' => $post[1],
				'post_date' => $post[2],
				'post_status' => 'publish',
				'post_type' => $post[3],
				'post_author' => 1,
				// Two pages takes no comments and has none, so its page has no comments section.
				'comment_status' => $post[0] === 'Two pages' ? 'closed' : 'open',
			),
			true
		);
		if (is_wp_error($id)) {
			fwrite(STDERR, $id->get_error_message() . "\n");
			exit(1);
		}
		$ids[$post[0]] = $id;
	}
	// Three comments, so that their avatars would use up the images that WordPress loads without loading="lazy"
	// if the comments were read before the post's content.
	$comments = array();
	foreach (array(array('Ada', 'A first comment.'), array('Ben', 'A second comment.'), array('Cy', 'A third comment.')) as $index => $written) {
		$comment = wp_insert_comment(
			array(
				'comment_post_ID' => $ids['Hello & welcome'],
				'comment_author' => $written[0],
				'comment_author_email' => strtolower($written[0]) . '@example.test',
				'comment_content' => $written[1],
				'comment_date' => sprintf('2026-01-02 12:0%d:00', $index),
				'comment_date_gmt' => sprintf('2026-01-02 12:0%d:00', $index),
				'comment_approved' => 1,
			)
		);
		if ($comment === false) {
			fwrite(STDERR, "a comment was not written\n");
			exit(1);
		}
		$comments[] = $comment;
	}
	$links = array();
	foreach ($ids as $title => $id) {
		$links[$title] = wp_make_link_relative((string) get_permalink($id));
	}
	wphx_print(array('ids' => $ids, 'links' => $links, 'name' => get_bloginfo('name'), 'comments' => $comments));
	exit(0);
}

if ($mode === 'front') {
	$static = $argv[2] === 'page';
	update_option('show_on_front', $static ? 'page' : 'posts');
	update_option('page_on_front', $static ? (int) $argv[3] : 0);
	update_option('page_for_posts', $static ? (int) $argv[4] : 0);
	wphx_print(
		array(
			'showOnFront' => get_option('show_on_front'),
			'pageOnFront' => (int) get_option('page_on_front'),
			'pageForPosts' => (int) get_option('page_for_posts'),
		)
	);
	exit(0);
}

if ($mode === 'registered') {
	$supports = array();
	foreach (array('title-tag', 'automatic-feed-links', 'custom-logo', 'post-thumbnails', 'wp-block-styles', 'responsive-embeds', 'custom-header', 'custom-background') as $feature) {
		$supports[$feature] = current_theme_supports($feature);
	}
	$html5 = get_theme_support('html5');
	wphx_print(
		array(
			'stylesheet' => get_stylesheet(),
			'menus' => get_registered_nav_menus(),
			'supports' => $supports,
			'html5' => is_array($html5) ? array_values($html5[0]) : $html5,
		)
	);
	exit(0);
}

if ($mode === 'decorate') {
	// As Appearance > Menus does, a menu goes only to a location that the active theme registered.
	if (!array_key_exists('primary', get_registered_nav_menus())) {
		fwrite(STDERR, "the active theme registers no primary menu location\n");
		exit(1);
	}
	require_once ABSPATH . 'wp-admin/includes/image.php';
	require_once ABSPATH . 'wp-admin/includes/nav-menu.php';
	$post = (int) $argv[2];
	$page = (int) $argv[3];
	// One image of WordPress itself in the uploads folder, as the media library keeps an upload.
	$uploads = wp_upload_dir();
	$file = $uploads['path'] . '/quiet-press-logo.png';
	copy(ABSPATH . WPINC . '/images/w-logo-blue.png', $file);
	$image = wp_insert_attachment(
		array(
			'post_mime_type' => 'image/png',
			'post_title' => 'Quiet Press logo',
			'post_status' => 'inherit',
		),
		$file,
		0,
		true
	);
	if (is_wp_error($image)) {
		fwrite(STDERR, $image->get_error_message() . "\n");
		exit(1);
	}
	wp_update_attachment_metadata($image, wp_generate_attachment_metadata($image, $file));
	set_post_thumbnail($post, $image);
	$menu = wp_create_nav_menu('Main');
	if (is_wp_error($menu)) {
		fwrite(STDERR, $menu->get_error_message() . "\n");
		exit(1);
	}
	$items = array(
		wp_update_nav_menu_item($menu, 0, array('menu-item-title' => 'Front page', 'menu-item-url' => home_url('/'), 'menu-item-type' => 'custom', 'menu-item-status' => 'publish')),
		wp_update_nav_menu_item($menu, 0, array('menu-item-object-id' => $page, 'menu-item-object' => 'page', 'menu-item-type' => 'post_type', 'menu-item-status' => 'publish')),
		wp_update_nav_menu_item($menu, 0, array('menu-item-object-id' => $post, 'menu-item-object' => 'post', 'menu-item-type' => 'post_type', 'menu-item-status' => 'publish')),
	);
	// Menu locations and the logo are theme mods, kept for each theme apart: both themes get the same.
	foreach (array('quiet-press', 'quiet-press-twin') as $stylesheet) {
		$mods = get_option('theme_mods_' . $stylesheet);
		$mods = is_array($mods) ? $mods : array();
		$mods['nav_menu_locations'] = array('primary' => $menu);
		$mods['custom_logo'] = $image;
		update_option('theme_mods_' . $stylesheet, $mods);
	}
	wphx_print(array('menu' => $menu, 'items' => count(array_filter($items, 'is_int')), 'image' => $image));
	exit(0);
}

if ($mode === 'themecheck') {
	wp_set_current_user(1);
	require_once WP_PLUGIN_DIR . '/theme-check/checkbase.php';
	require_once WP_PLUGIN_DIR . '/theme-check/main.php';
	$theme = wp_get_theme($argv[2]);
	ob_start();
	$success = run_themechecks_against_theme($theme, $argv[2]);
	ob_end_clean();
	// Each check's messages as the plugin's own WP-CLI command reads them: the type in a <span>, then the text.
	$messages = array();
	foreach ($GLOBALS['themechecks'] as $check) {
		if ($check instanceof themecheck) {
			foreach ((array) $check->getError() as $message) {
				$type = '';
				$text = (string) $message;
				if (preg_match('/<span[^>]*>(.*?)<\/span>(.*)/s', $text, $parts) === 1) {
					$type = $parts[1];
					$text = $parts[2];
				}
				$messages[] = array(
					'type' => trim(rtrim(html_entity_decode(wp_strip_all_tags($type), ENT_QUOTES, 'UTF-8'), ':')),
					'value' => trim(ltrim(html_entity_decode(wp_strip_all_tags($text), ENT_QUOTES, 'UTF-8'), ': ')),
				);
			}
		}
	}
	wphx_print(array('success' => $success, 'messages' => $messages));
	exit(0);
}

if ($mode === 'delete') {
	wp_set_current_user(1);
	WP_Filesystem();
	$result = delete_theme($argv[2]);
	wphx_print(
		array(
			'result' => $result === true,
			'exists' => is_dir(get_theme_root() . '/' . $argv[2]),
			'active' => get_stylesheet(),
		)
	);
	exit(0);
}

if ($mode === 'language') {
	// sanitize_option() keeps the old value unless WP_LANG_DIR holds the locale's core translation.
	update_option('WPLANG', $argv[2] === 'default' ? '' : $argv[2]);
	wphx_print(array('WPLANG' => get_option('WPLANG')));
	exit(0);
}

if ($mode === 'header') {
	// WP_Theme::display() translates the header with the theme's text domain, as Appearance > Themes does.
	$theme = wp_get_theme($argv[2]);
	wphx_print(
		array(
			'locale' => determine_locale(),
			'name' => $theme->display('Name', false),
			'description' => $theme->display('Description', false),
		)
	);
	exit(0);
}

fwrite(STDERR, "unknown mode {$mode}\n");
exit(2);
