<?php
/**
 * The WordPress side of scripts/scaffold/test-theme.py, run with the PHP of
 * the site's container. Each mode prints one JSON object.
 *
 *   serve                      serve the site as http://wordpress-mysql, the
 *                              name the Playwright container reaches it by
 *   install <zip> <extractor>  install a theme ZIP as Appearance > Themes >
 *                              Add New Theme > Upload Theme does
 *                              (Theme_Upgrader), with ZipArchive or PclZip
 *   activate <stylesheet>      switch to the theme as Appearance > Themes does
 *   seed                       write the posts, pages and comment the test reads
 *   front posts                show the latest posts on the front page
 *   front page <front> <posts> show the page <front> on the front page, and
 *                              the latest posts on the page <posts>
 *   delete <stylesheet>        delete the theme as Appearance > Themes does
 */

declare(strict_types=1);

if ($argc < 2) {
	fwrite(STDERR, "usage: theme-wordpress.php serve|install|activate|seed|front|delete ...\n");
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

if ($mode === 'install') {
	// The upload screen runs as an administrator; the upgrader writes as the web server user.
	wp_set_current_user(1);
	if ($argv[3] === 'pclzip') {
		add_filter('unzip_file_use_ziparchive', '__return_false');
	}
	WP_Filesystem();
	$upgrader = new Theme_Upgrader(new Automatic_Upgrader_Skin());
	ob_start();
	$result = $upgrader->install($argv[2]);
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

fwrite(STDERR, "unknown mode {$mode}\n");
exit(2);
