<?php

declare(strict_types=1);

// Test-only helper for the first-vertical WordPress check, run with PHP inside
// the WordPress container:
//
//   prepare <subscriber-login> <subscriber-password>
//       Serve the site as http://wordpress-mariadb, the name the Playwright
//       container reaches it by, create a subscriber account, and store the
//       administrator's editor preferences.
//   recipes <author-login> <author-password>
//       With Recipe Cards active, add two courses and seven published recipes,
//       one day apart, among them one with markup in its name and one with a
//       password; then draft, pending, scheduled (future), private and trashed
//       recipes, all newer than the published ones, one draft by a new author
//       account, whose editor preferences are stored too; and a blog post and a
//       page. Print their ids.
//   stored <post-id>
//       Print a post's type, status and title, its custom fields that start
//       with _recipe_cards_, and its terms, from the database tables: also
//       those of a post type and a taxonomy that no plugin declares any more.
//   options <name>...
//       Print each option's raw database value, or null when it has no row.
//   language <locale>|default
//       Set the site language (the WPLANG option), as Settings > General
//       does; "default" sets English (United States), the empty value.
//   decoy <name> <value>
//       Store an option that the plugin does not own, which deleting the
//       plugin must keep; print its raw database value.
//   script-debug on|off
//       Add SCRIPT_DEBUG to wp-config.php, or remove it again. With it,
//       WordPress loads the development builds of its scripts, among them
//       React's, which reports React's warnings to the browser console.
//
// The plugin itself is installed, activated and removed through WordPress's
// own installer and plugin functions (plugin-zip-wordpress.php and
// activate-plugin.php); this helper never touches its files.

if ($argc < 2) {
    fwrite(STDERR, "usage: first-vertical-wordpress.php prepare <login> <password> | recipes <login> <password> | stored <post-id> | options <name>... | decoy <name> <value> | language <locale>|default | script-debug on|off\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpress-mariadb';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpress-mariadb';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';

/**
 * Stores the user's editor preferences, as after a first visit: no welcome guide, and no patterns to choose for a page.
 *
 * WordPress 7.0 asks the server for the preferences of a user who has none while the editor loads, and its answer
 * replaces what a script has set in the browser before: the guide then comes back and covers the editor.
 */
function wordpresshx_store_editor_preferences(int $user_id): void
{
    global $wpdb;
    $preferences = array(
        '_modified' => gmdate('c'),
        'core' => array('enableChoosePatternModal' => false),
        'core/edit-post' => array('welcomeGuide' => false),
    );
    update_user_meta($user_id, $wpdb->get_blog_prefix() . 'persisted_preferences', $preferences);
}

$command = $argv[1];
if ('prepare' === $command && 4 === $argc) {
    update_option('home', 'http://wordpress-mariadb', false);
    update_option('siteurl', 'http://wordpress-mariadb', false);
    $user_id = wp_insert_user(
        array(
            'user_login' => $argv[2],
            'user_pass' => $argv[3],
            'user_email' => $argv[2] . '@example.invalid',
            'role' => 'subscriber',
        )
    );
    if (is_wp_error($user_id)) {
        fwrite(STDERR, $user_id->get_error_message() . "\n");
        exit(1);
    }
    wordpresshx_store_editor_preferences(get_user_by('login', 'wordpresshx_admin')->ID);
    echo wp_json_encode(
        array(
            'home' => home_url(),
            'subscriber' => array(
                'roles' => get_userdata($user_id)->roles,
                'editPosts' => user_can($user_id, 'edit_posts'),
                'manageOptions' => user_can($user_id, 'manage_options'),
            ),
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

if ('recipes' === $command && 4 === $argc) {
    $check = static function ($value) {
        if (is_wp_error($value)) {
            fwrite(STDERR, $value->get_error_message() . "\n");
            exit(1);
        }
        return $value;
    };
    $author = $check(wp_insert_user(array('user_login' => $argv[2], 'user_pass' => $argv[3], 'user_email' => $argv[2] . '@example.invalid', 'role' => 'author')));
    wordpresshx_store_editor_preferences($author);
    $brunch = $check(wp_insert_term('Breakfast & brunch', 'recipe_cards_course'))['term_id'];
    $dessert = $check(wp_insert_term('Dessert', 'recipe_cards_course'))['term_id'];
    // Store each name exactly as written, as for a user with unfiltered_html.
    kses_remove_filters();
    // Fields that are not given stay without a database row, so the plugin's defaults apply.
    $insert = static function (string $name, string $date, array $fields = array(), array $meta = array(), array $courses = array()) use ($check): int {
        $id = $check(wp_insert_post(array_merge(array('post_type' => 'recipe_cards_recipe', 'post_status' => 'publish', 'post_title' => $name, 'post_date' => $date . ' 12:00:00', 'post_author' => 1), $fields), true));
        foreach ($meta as $field => $value) {
            update_post_meta($id, '_recipe_cards_' . $field, $value);
        }
        $check(wp_set_object_terms($id, $courses, 'recipe_cards_course'));
        return $id;
    };
    $published = array(
        'protected' => $insert('Secret soup', '2020-01-01', array('post_password' => 'lemon')),
        'hostile' => $insert('<script>alert("latest")</script> & <img src=x onerror=alert(1)>', '2020-01-02'),
        'pancakes' => $insert('Pancake basics', '2020-01-03', array(), array('minutes' => 20)),
        'waffles' => $insert('Waffles for two', '2020-01-04', array(), array('minutes' => 25, 'servings' => 2), array($brunch)),
        'crepes' => $insert('Crepes without a pan', '2020-01-05'),
        'syrup' => $insert('Syrup, three ways', '2020-01-06', array(), array('minutes' => 1, 'servings' => 1, 'vegetarian' => true)),
        'lemon' => $insert('Lemon <em>pancakes</em> & "syrup"', '2020-01-07', array(), array('minutes' => 35, 'vegetarian' => true), array($dessert, $brunch)),
    );
    $trashed = $insert('Burnt toast', '2020-01-13');
    wp_trash_post($trashed);
    $ids = array(
        'published' => $published,
        'dessert' => $dessert,
        'authorDraft' => $insert("Draft: author's bread", '2020-01-08', array('post_status' => 'draft', 'post_author' => $author)),
        'staffDraft' => $insert('Draft: staff menu', '2020-01-09', array('post_status' => 'draft')),
        'pending' => $insert('Pending: chef review', '2020-01-10', array('post_status' => 'pending')),
        // A date in the future keeps the status future (WordPress publishes a past one).
        'future' => $insert('Scheduled: spring menu', '2099-01-01', array('post_status' => 'future')),
        'private' => $insert('Private: family recipe', '2020-01-12', array('post_status' => 'private')),
        'trashed' => $trashed,
        'blogPost' => $insert('Notes from the kitchen', '2020-01-14', array('post_type' => 'post')),
        'page' => $insert('About the kitchen', '2020-01-15', array('post_type' => 'page')),
    );
    // The stored type and status of each, so the check can confirm each kind of post exists as intended.
    foreach (array('authorDraft', 'staffDraft', 'pending', 'future', 'private', 'trashed', 'blogPost', 'page') as $name) {
        $ids['stored'][$name] = get_post_field('post_type', $ids[$name], 'raw') . '/' . get_post_field('post_status', $ids[$name], 'raw');
    }
    $ids['author'] = array('roles' => get_userdata($author)->roles, 'editPosts' => user_can($author, 'edit_posts'), 'editOthersPosts' => user_can($author, 'edit_others_posts'));
    $ids['names'] = array_map(static function (int $id): string {
        return get_post_field('post_title', $id, 'raw');
    }, $published);
    echo wp_json_encode($ids, JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ('stored' === $command && 3 === $argc) {
    global $wpdb;
    $id = (int) $argv[2];
    $meta = array();
    foreach ($wpdb->get_results($wpdb->prepare("SELECT meta_key, meta_value FROM {$wpdb->postmeta} WHERE post_id = %d ORDER BY meta_key", $id)) as $row) {
        if (0 === strpos($row->meta_key, '_recipe_cards_')) {
            $meta[$row->meta_key][] = $row->meta_value;
        }
    }
    $terms = $wpdb->get_results($wpdb->prepare("SELECT x.taxonomy, t.slug, t.name FROM {$wpdb->term_relationships} r JOIN {$wpdb->term_taxonomy} x ON x.term_taxonomy_id = r.term_taxonomy_id JOIN {$wpdb->terms} t ON t.term_id = x.term_id WHERE r.object_id = %d ORDER BY t.name", $id));
    $post = $wpdb->get_row($wpdb->prepare("SELECT post_type, post_status, post_title FROM {$wpdb->posts} WHERE ID = %d", $id));
    echo wp_json_encode(
        array(
            'post' => null === $post ? null : "{$post->post_type}/{$post->post_status}/{$post->post_title}",
            'meta' => $meta,
            'courses' => array_map(static function ($term) {
                return "{$term->taxonomy}/{$term->slug}/{$term->name}";
            }, $terms),
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

if ('options' === $command && $argc > 2) {
    global $wpdb;
    $rows = array();
    foreach (array_slice($argv, 2) as $name) {
        // get_row, not get_var: get_var reports an empty value as null.
        $row = $wpdb->get_row(
            $wpdb->prepare("SELECT option_value FROM {$wpdb->options} WHERE option_name = %s", $name),
            ARRAY_A
        );
        $rows[$name] = null === $row ? null : $row['option_value'];
    }
    echo wp_json_encode($rows, JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ('language' === $command && 3 === $argc) {
    update_option('WPLANG', 'default' === $argv[2] ? '' : $argv[2]);
    echo wp_json_encode(array('WPLANG' => get_option('WPLANG'))), "\n";
    exit(0);
}

if ('decoy' === $command && 4 === $argc) {
    if (!add_option($argv[2], $argv[3], '', false)) {
        fwrite(STDERR, "the decoy option exists already\n");
        exit(1);
    }
    echo wp_json_encode(array($argv[2] => get_option($argv[2])), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ('script-debug' === $command && 3 === $argc && in_array($argv[2], array('on', 'off'), true)) {
    // The line goes above the image's "stop editing" line, so it is defined
    // before wp-settings.php runs (wp-config-docker.php in the image).
    $path = ABSPATH . 'wp-config.php';
    $line = "define( 'SCRIPT_DEBUG', true );\n";
    $anchor = "/* That's all, stop editing! Happy publishing. */";
    $config = str_replace($line, '', (string) file_get_contents($path));
    if (1 !== substr_count($config, $anchor)) {
        fwrite(STDERR, "wp-config.php has no single stop-editing line\n");
        exit(1);
    }
    if ('on' === $argv[2]) {
        $config = str_replace($anchor, $line . $anchor, $config);
    }
    file_put_contents($path, $config);
    // Apache's opcode cache looks for a changed file only once in this many seconds;
    // a request before that would still run without the change.
    sleep((int) ini_get('opcache.revalidate_freq') + 1);
    echo wp_json_encode(array('scriptDebug' => 'on' === $argv[2])), "\n";
    exit(0);
}

fwrite(STDERR, "unknown command\n");
exit(2);
