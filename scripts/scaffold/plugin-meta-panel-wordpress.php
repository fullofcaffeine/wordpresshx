<?php

declare(strict_types=1);

// Observe the meta panel plugin of scripts/scaffold/test-plugin-meta-panel.py
// inside WordPress 7.0 through public APIs only.
//
//   prepare                  an editor without manage_options, with the test
//                            password; both users' editor preferences removed,
//                            so each opens the block editor as a new user
//   adopt                    a draft task of the administrator whose estimate
//                            row holds 3000000000, outside the Int range, as a
//                            key adopted with @:key may hold from before
//   chore                    a draft chore of the administrator whose effort is
//                            2147483647, the largest Int, and which is archived
//                            (the field that its panel hides)
//   registered               the plugin's filters of the editor settings and of
//                            its post types' REST updates
//   settings <login> <post>  the plugin's key of the block editor settings that
//                            WordPress gives the user for the post (or for no
//                            post with 0), and whether another key survives
//   read <post>              each meta value of the post: its stored rows, or
//                            null for none, what get_post_meta reads, and what
//                            the REST API answers an administrator
//   edges                    what the generated settings filter returns when
//                            WordPress's arguments are not what it passes

if ($argc < 2 || !in_array($argv[1], array('prepare', 'adopt', 'chore', 'registered', 'settings', 'read', 'edges'), true)) {
    fwrite(STDERR, "usage: plugin-meta-panel-wordpress.php prepare|adopt|chore|registered|settings <login> <post>|read <post>|edges\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpress-mariadb';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpress-mariadb';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';

$mode = $argv[1];
$keys = array(
    'task_panel_task' => array('_task_panel_due', '_task_panel_done', '_task_panel_estimate'),
    'task_panel_review' => array('_task_panel_score'),
    'task_panel_chore' => array('_task_panel_room', '_task_panel_effort', '_task_panel_urgent', '_task_panel_archived'),
);
$settingsKey = 'wphx_task_panel_post_meta';
$bridge = 'Task\\Panel\\PrivateBridge';

if ($mode === 'prepare') {
    $editor = get_user_by('login', 'wordpresshx_editor');
    if ($editor === false) {
        $editorId = wp_insert_user(
            array(
                'user_login' => 'wordpresshx_editor',
                'user_pass' => 'wordpresshx-test-only',
                'user_email' => 'editor@wordpresshx.test',
                'role' => 'editor',
            )
        );
        if (is_wp_error($editorId)) {
            fwrite(STDERR, $editorId->get_error_message() . "\n");
            exit(1);
        }
        $editor = get_user_by('id', $editorId);
    }
    $users = array();
    foreach (array('wordpresshx_admin', 'wordpresshx_editor') as $login) {
        $user = get_user_by('login', $login);
        // The block editor keeps each user's preferences, among them the open panels, in this user meta.
        delete_user_meta($user->ID, $GLOBALS['wpdb']->get_blog_prefix() . 'persisted_preferences');
        $users[$login] = array(
            'roles' => array_values($user->roles),
            'manageOptions' => user_can($user, 'manage_options'),
            'preferences' => get_user_meta($user->ID, $GLOBALS['wpdb']->get_blog_prefix() . 'persisted_preferences', true),
        );
    }
    echo wp_json_encode($users, JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ($mode === 'adopt') {
    $postId = wp_insert_post(
        array(
            'post_type' => 'task_panel_task',
            'post_title' => 'Adopted task',
            'post_status' => 'draft',
            'post_author' => get_user_by('login', 'wordpresshx_admin')->ID,
        ),
        true
    );
    if (is_wp_error($postId)) {
        fwrite(STDERR, $postId->get_error_message() . "\n");
        exit(1);
    }
    // Written past the plugin's sanitize callback, which would store the default instead.
    $GLOBALS['wpdb']->insert(
        $GLOBALS['wpdb']->postmeta,
        array('post_id' => $postId, 'meta_key' => '_task_panel_estimate', 'meta_value' => '3000000000')
    );
    wp_cache_delete($postId, 'post_meta');
    echo wp_json_encode(array('post' => $postId, 'rows' => get_metadata_raw('post', $postId, '_task_panel_estimate')), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ($mode === 'chore') {
    $postId = wp_insert_post(
        array(
            'post_type' => 'task_panel_chore',
            'post_title' => 'Largest chore',
            'post_status' => 'draft',
            'post_author' => get_user_by('login', 'wordpresshx_admin')->ID,
        ),
        true
    );
    if (is_wp_error($postId)) {
        fwrite(STDERR, $postId->get_error_message() . "\n");
        exit(1);
    }
    // Through the plugin's sanitize callbacks, which keep a value in the Int range and store a Bool as '1' or '0'.
    update_post_meta($postId, '_task_panel_effort', 2147483647);
    update_post_meta($postId, '_task_panel_archived', true);
    echo wp_json_encode(
        array(
            'post' => $postId,
            'rows' => get_metadata_raw('post', $postId, '_task_panel_effort'),
            'archived' => get_metadata_raw('post', $postId, '_task_panel_archived'),
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

if ($mode === 'registered') {
    $restFilters = array();
    foreach (array_keys($keys) as $postType) {
        $restFilters[$postType] = has_filter("rest_pre_insert_{$postType}", array($bridge, "meta_rest_unchanged_{$postType}"));
    }
    echo wp_json_encode(
        array(
            'editorSettings' => has_filter('block_editor_settings_all', array($bridge, 'editorPostMetaSettings')),
            'restUnchanged' => $restFilters,
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

if ($mode === 'settings') {
    $user = get_user_by('login', $argv[2]);
    wp_set_current_user($user->ID);
    $postId = (int) $argv[3];
    $context = new WP_Block_Editor_Context($postId === 0 ? array('name' => 'core/edit-site') : array('post' => get_post($postId)));
    // The editor's page has the script and style registries; this command line request makes them, as WordPress would.
    wp_scripts();
    wp_styles();
    $settings = get_block_editor_settings(array('wordpresshxProbe' => true), $context);
    echo wp_json_encode(
        array(
            'panel' => array_key_exists($settingsKey, $settings) ? $settings[$settingsKey] : null,
            'otherKept' => ($settings['wordpresshxProbe'] ?? false) === true,
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

if ($mode === 'edges') {
    // Settings that are no array, and a context that is no WP_Block_Editor_Context, pass unchanged.
    $method = array($bridge, 'editorPostMetaSettings');
    echo wp_json_encode(
        array(
            'notArray' => call_user_func($method, 'settings', new WP_Block_Editor_Context(array('post' => get_post(1)))),
            'notContext' => call_user_func($method, array('kept' => true), 'context'),
            'noContext' => call_user_func($method, array('kept' => true), null),
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

$postId = (int) $argv[2];
$post = get_post($postId);
wp_set_current_user(get_user_by('login', 'wordpresshx_admin')->ID);
$request = new WP_REST_Request('GET', "/wp/v2/{$post->post_type}/{$postId}");
$request->set_param('context', 'edit');
$response = rest_do_request($request);
$restMeta = $response->get_data()['meta'] ?? null;
$values = array();
foreach ($keys[$post->post_type] as $key) {
    $values[$key] = array(
        'rows' => get_metadata_raw('post', $postId, $key),
        'reads' => get_post_meta($postId, $key, true),
        'rest' => is_array($restMeta) && array_key_exists($key, $restMeta) ? $restMeta[$key] : 'missing',
    );
}
echo wp_json_encode(array('status' => $response->get_status(), 'author' => get_the_author_meta('user_login', (int) $post->post_author), 'meta' => $values), JSON_UNESCAPED_SLASHES), "\n";
