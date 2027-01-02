<?php

declare(strict_types=1);

// Observe the meta panel plugin of scripts/scaffold/test-plugin-meta-panel.py
// inside WordPress 7.0 through public APIs only.
//
//   prepare                  an editor without manage_options and a German-speaking
//                            administrator, with each user's editor preferences as after
//                            a first visit (docker/wordpress/editor-preferences.php).
//                            Only the German-speaking administrator enables Custom Fields.
//   adopt                    a draft task of the administrator whose estimate
//                            row holds 3000000000, outside the Int range, as a
//                            key adopted with @:key may hold from before
//   chore                    a draft chore of the administrator whose effort is
//                            2147483647, the largest Int, and which is archived
//                            (the field that its panel hides); its day row holds
//                            'sunday', none of the field's words
//   days                     published chores whose day rows hold words that the
//                            field does not have, and what the REST API and the
//                            plugin's own reads and writes make of them
//   day-blocks               a published post with blocks whose day is a word of
//                            the set, no word of it, and left out: the HTML that
//                            WordPress shows, and the plugin's render callback
//                            called without WordPress's check of the attributes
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

if ($argc < 2 || !in_array($argv[1], array('prepare', 'adopt', 'chore', 'days', 'day-blocks', 'registered', 'settings', 'read', 'edges'), true)) {
    fwrite(STDERR, "usage: plugin-meta-panel-wordpress.php prepare|adopt|chore|days|day-blocks|registered|settings <login> <post>|read <post>|edges\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpress-mariadb';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpress-mariadb';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';
require_once '/opt/wordpresshx/editor-preferences.php';

$mode = $argv[1];
$keys = array(
    'task_panel_task' => array('_task_panel_due', '_task_panel_done', '_task_panel_estimate'),
    'task_panel_review' => array('_task_panel_score', 'review_votes'),
    'task_panel_chore' => array('_task_panel_room', '_task_panel_effort', '_task_panel_urgent', '_task_panel_archived', '_task_panel_day', '_task_panel_backup'),
);
$settingsKey = 'wphx_task_panel_post_meta';
$bridge = 'Task\\Panel\\PrivateBridge';

// A chore's day row, written past the plugin's sanitize callback, as an earlier version of the plugin may have left it.
$leaveDay = static function (int $postId, string $word): void {
    $GLOBALS['wpdb']->insert($GLOBALS['wpdb']->postmeta, array('post_id' => $postId, 'meta_key' => '_task_panel_day', 'meta_value' => $word));
    wp_cache_delete($postId, 'post_meta');
};

if ($mode === 'prepare') {
    $users = array();
    foreach (array('wordpresshx_admin', 'wordpresshx_editor', 'wordpresshx_translator') as $login) {
        if ($login !== 'wordpresshx_admin' && !get_user_by('login', $login)) {
            $translator = $login === 'wordpresshx_translator';
            $id = wp_insert_user(
                array(
                    'user_login' => $login,
                    'user_pass' => 'wordpresshx-test-only',
                    'user_email' => $login . '@wordpresshx.test',
                    'role' => $translator ? 'administrator' : 'editor',
                    'locale' => $translator ? 'de_DE' : 'en_US',
                )
            );
            if (is_wp_error($id)) {
                fwrite(STDERR, $id->get_error_message() . "\n");
                exit(1);
            }
        }
        $user = get_user_by('login', $login);
        // The block editor keeps each user's preferences, among them the open panels, in user meta: here none but these.
        wordpresshx_store_editor_preferences($user->ID);
        // Exercise the two saves only for the administrator who checks the translated title.
        if ($login === 'wordpresshx_translator') {
            update_user_meta($user->ID, 'enable_custom_fields', true);
        }
        $users[$login] = array(
            'roles' => array_values($user->roles),
            'locale' => get_user_locale($user),
            'manageOptions' => user_can($user, 'manage_options'),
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
    $leaveDay($postId, 'sunday');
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

if ($mode === 'days') {
    wp_set_current_user(get_user_by('login', 'wordpresshx_admin')->ID);
    $posts = array();
    foreach (array('unset' => null, 'weekend' => 'weekend', 'case' => 'Weekend', 'space' => 'weekend ', 'gone' => 'sunday', 'empty' => '', 'array' => serialize(array('weekend'))) as $title => $word) {
        $posts[$title] = wp_insert_post(array('post_type' => 'task_panel_chore', 'post_title' => $title, 'post_status' => 'publish'));
        if ($word !== null) {
            $leaveDay($posts[$title], $word);
        }
    }
    $send = static function (string $method, string $path, array $body = array()) {
        $request = new WP_REST_Request($method, $path);
        $request->set_body_params($body);
        $request->set_header('Content-Type', 'application/json');
        $request->set_body(wp_json_encode($body));
        $response = rest_do_request($request);
        return array($response->get_status(), $response->get_data());
    };
    $day = static function (int $postId) use ($send) {
        return $send('GET', "/wp/v2/task_panel_chore/{$postId}")[1]['meta']['_task_panel_day'];
    };
    $result = array('core' => array_map($day, $posts), 'refused' => array(), 'plan' => array());
    foreach (array('sunday', 'Weekend', 'weekend ', '') as $word) {
        list($status, $data) = $send('POST', "/wp/v2/task_panel_chore/{$posts['unset']}", array('meta' => array('_task_panel_day' => $word)));
        $result['refused'][$word] = array($status, $data['code'] ?? null);
    }
    $plan = static function (int $postId, string $word) use ($send) {
        $answer = $send('POST', "/task-panel/v1/chores/{$postId}", array('day' => $word));
        if (is_array($answer[1])) {
            sort($answer[1]);
        }
        return $answer;
    };
    foreach (array('any', 'workday', 'weekend') as $word) {
        $result['plan'][$word] = $plan(0, $word);
    }
    // A write through the plugin's own Haxe code replaces the unknown word.
    $result['written'] = $plan($posts['gone'], 'workday');
    $result['stored'] = get_metadata_raw('post', $posts['gone'], '_task_panel_day');
    foreach ($posts as $postId) {
        wp_delete_post($postId, true);
    }
    echo wp_json_encode($result, JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ($mode === 'day-blocks') {
    // The words are written as a post from another version of the plugin, or an import, may hold them.
    $note = '<p class="wp-block-task-panel-day-note day-note">Whenever</p>';
    $content = '<!-- wp:task-panel/day-note {"day":"sunday"} -->' . $note . '<!-- /wp:task-panel/day-note -->';
    foreach (array(' {"day":"weekend"}', ' {"day":"sunday"}', ' {"day":["weekend"]}', '') as $attributes) {
        $content .= "<!-- wp:task-panel/day-badge{$attributes} /-->";
    }
    $postId = wp_insert_post(
        array(
            'post_title' => 'Stored days',
            'post_status' => 'publish',
            'post_author' => get_user_by('login', 'wordpresshx_admin')->ID,
            'post_content' => wp_slash($content),
        ),
        true
    );
    if (is_wp_error($postId)) {
        fwrite(STDERR, $postId->get_error_message() . "\n");
        exit(1);
    }
    $registry = WP_Block_Type_Registry::get_instance();
    $callback = $registry->get_registered('task-panel/day-badge')->render_callback;
    $texts = static function (string $html): array {
        preg_match_all('~<p[^>]*>(.*?)</p>~s', $html, $matches);
        return array_map('trim', $matches[1]);
    };
    echo wp_json_encode(
        array(
            'post' => $postId,
            'note' => $registry->get_registered('task-panel/day-note')->attributes['day'],
            'badge' => $registry->get_registered('task-panel/day-badge')->attributes['day'],
            'shown' => $texts(do_blocks(get_post($postId)->post_content)),
            'direct' => array_map(static fn($day) => $texts($callback(array('day' => $day)))[0], array('weekend', 'sunday', 'Weekend', 3, null)),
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
