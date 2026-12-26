<?php

declare(strict_types=1);

// Test-only helper for the first-vertical WordPress check, run with PHP inside
// the WordPress container:
//
//   prepare <subscriber-login> <subscriber-password>
//       Serve the site as http://wordpress-mariadb, the name the Playwright
//       container reaches it by, and create a subscriber account.
//   posts <author-login> <author-password>
//       Replace the blog posts with six published ones, one day apart, then
//       add an older hostile title and an older password-protected post,
//       drafts (two by a new author account, two newer ones by others), a
//       pending post, a scheduled (future) post, a private post, a trashed
//       post, a page, an attachment, a revision and a post of an unregistered
//       custom type; print their ids.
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
    fwrite(STDERR, "usage: first-vertical-wordpress.php prepare <login> <password> | posts <login> <password> | options <name>... | decoy <name> <value> | language <locale>|default | script-debug on|off\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpress-mariadb';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpress-mariadb';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';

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

if ('posts' === $command && 4 === $argc) {
    $author = wp_insert_user(
        array(
            'user_login' => $argv[2],
            'user_pass' => $argv[3],
            'user_email' => $argv[2] . '@example.invalid',
            'role' => 'author',
        )
    );
    if (is_wp_error($author)) {
        fwrite(STDERR, $author->get_error_message() . "\n");
        exit(1);
    }
    // Start without blog posts: the fresh install's "Hello world!" would
    // otherwise be the newest one.
    foreach (get_posts(array('post_type' => 'post', 'post_status' => 'any', 'numberposts' => -1, 'fields' => 'ids')) as $old) {
        wp_delete_post($old, true);
    }
    // Store each title exactly as written, as for a user with unfiltered_html.
    kses_remove_filters();
    $insert = static function (array $fields): int {
        $id = wp_insert_post(array_merge(array('post_content' => ''), $fields), true);
        if (is_wp_error($id)) {
            fwrite(STDERR, $id->get_error_message() . "\n");
            exit(1);
        }
        return $id;
    };
    $titles = array(
        'Pancake basics',
        'Waffles for two',
        'Crepes without a pan',
        'Syrup, three ways',
        'Batter that rests',
        'Recipe: Lemon <em>pancakes</em> & "syrup"',
    );
    $published = array();
    foreach ($titles as $index => $title) {
        // Dates in the past, one day apart, so the last one is the newest.
        $published[] = $insert(array('post_title' => $title, 'post_status' => 'publish', 'post_date' => sprintf('2020-01-0%d 12:00:00', $index + 1)));
    }
    // Older than all of them, so only a list of more than six posts shows it.
    $hostile = $insert(array('post_title' => '<script>alert("latest")</script> & <img src=x onerror=alert(1)>', 'post_status' => 'publish', 'post_date' => '2019-12-31 12:00:00'));
    // Older still: published with a password. WordPress lists it with its title.
    $protected = $insert(array('post_title' => 'Secret soup', 'post_status' => 'publish', 'post_password' => 'lemon', 'post_date' => '2019-12-30 12:00:00'));
    $trashed = $insert(array('post_title' => 'Burnt toast', 'post_status' => 'publish', 'post_date' => '2020-01-07 12:00:00'));
    wp_trash_post($trashed);
    $ids = array(
        'published' => $published,
        'hostile' => $hostile,
        'protected' => $protected,
        // The author's drafts are older than two drafts by others, so the two
        // newest drafts are not the author's.
        'authorDrafts' => array(
            $insert(array('post_title' => "Draft: author's soup", 'post_status' => 'draft', 'post_author' => $author, 'post_date' => '2020-01-05 12:00:00')),
            $insert(array('post_title' => "Draft: author's bread", 'post_status' => 'draft', 'post_author' => $author, 'post_date' => '2020-01-06 12:00:00')),
        ),
        'staffDraft' => $insert(array('post_title' => 'Draft: staff menu', 'post_status' => 'draft', 'post_author' => 1, 'post_date' => '2020-01-10 12:00:00')),
        'draft' => $insert(array('post_title' => 'Draft: tomorrow', 'post_status' => 'draft', 'post_date' => '2020-01-08 12:00:00')),
        'private' => $insert(array('post_title' => 'Private: family recipe', 'post_status' => 'private', 'post_date' => '2020-01-09 12:00:00')),
        // Newer than every published post, but not published.
        'pending' => $insert(array('post_title' => 'Pending: chef review', 'post_status' => 'pending', 'post_date' => '2020-01-11 12:00:00')),
        // A date in the future keeps the status future (WordPress publishes a past one).
        'future' => $insert(array('post_title' => 'Scheduled: spring menu', 'post_status' => 'future', 'post_date' => '2099-01-01 12:00:00')),
        'trashed' => $trashed,
        'page' => $insert(array('post_title' => 'About the kitchen', 'post_type' => 'page', 'post_status' => 'publish', 'post_date' => '2020-01-12 12:00:00')),
        'attachment' => $insert(array('post_title' => 'Lemon photo', 'post_type' => 'attachment', 'post_status' => 'inherit', 'post_mime_type' => 'image/jpeg')),
        'revision' => $insert(array('post_title' => 'Pancake basics, older', 'post_type' => 'revision', 'post_status' => 'inherit', 'post_parent' => $published[0], 'post_name' => $published[0] . '-revision-v1')),
        'custom' => $insert(array('post_title' => 'A cookbook', 'post_type' => 'wphx_cookbook', 'post_status' => 'publish')),
    );
    // The stored type and status of each, so the check can confirm each kind
    // of post exists as intended. get_post_status() would report the
    // unattached attachment as publish; the stored status is inherit.
    $stored = array();
    foreach (array('draft', 'pending', 'future', 'private', 'trashed', 'page', 'attachment', 'revision', 'custom', 'protected') as $name) {
        $stored[$name] = get_post_field('post_type', $ids[$name], 'raw') . '/' . get_post_field('post_status', $ids[$name], 'raw');
    }
    $ids['stored'] = $stored;
    $ids['authorId'] = $author;
    $ids['author'] = array('roles' => get_userdata($author)->roles, 'editPosts' => user_can($author, 'edit_posts'), 'editOthersPosts' => user_can($author, 'edit_others_posts'));
    $ids['titles'] = array_map(static function (int $id): string {
        return get_post_field('post_title', $id, 'raw');
    }, $published);
    $ids['hostileTitle'] = get_post_field('post_title', $hostile, 'raw');
    $ids['protectedPassword'] = get_post_field('post_password', $protected, 'raw');
    echo wp_json_encode($ids, JSON_UNESCAPED_SLASHES), "\n";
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
