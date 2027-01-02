<?php

declare(strict_types=1);

// Observe a generated plugin's post type, post meta and taxonomies inside
// WordPress 7.0 through public APIs only. Used by
// scripts/scaffold/test-plugin-content.py.
//
//   prepare                  pretty permalinks; users with application passwords
//   registered <bridge>      the registered post type, its meta, the taxonomies, and the hooks
//   rules                    the stored rewrite rules of the post type's and the terms' URLs
//   direct <post> <bridge>   writes that other PHP code makes with update_post_meta,
//                            and who may write each meta value
//   phpsave <user>           a task created and updated with wp_insert_post and
//                            wp_update_post, and its title after each; then the
//                            auto-draft that Add New creates, and its title; then
//                            a core post created with wp_insert_post, and its title
//   tasks <title>            up to two tasks with this title, to check that a
//                            request created just one and who owns it
//   stored <post>            each meta value's stored rows, or null for none, and
//                            the value that get_post_meta reads
//   content                  every post but the revisions, with its terms and its meta
//   hostile <user> <file>    writes each [key, text] of the JSON file with
//                            update_post_meta, each to a new draft; then the due
//                            date of each draft the file names, and each value
//                            written, as WordPress reads the stored rows
//   deactivate <plugin>      deactivate the plugin as the Plugins screen does

if ($argc < 2 || !in_array($argv[1], array('prepare', 'registered', 'rules', 'direct', 'phpsave', 'tasks', 'stored', 'content', 'hostile', 'deactivate'), true)) {
    fwrite(STDERR, "usage: plugin-content-wordpress.php prepare|registered|rules|direct|phpsave|tasks|stored|content|hostile|deactivate ...\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpresshx.test';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpresshx.test';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require '/var/www/html/wp-load.php';

$mode = $argv[1];
$post_type = 'task_board_task';
$keys = array('_task_board_due', '_task_board_done', '_task_board_estimate');
$taxonomies = array('task_board_topic', 'task_board_label');
// The stored rewrite rules of the plugin's URLs, by the first part of their pattern.
$prefixes = array('task' => 'task/', 'topic' => 'topic/', 'label' => 'label/');

if ($mode === 'prepare') {
    // Before activation, the stored rewrite rules are complete for this
    // structure without the post type, so its URLs work after activation only
    // when the activation flush rewrote them; WordPress builds missing rules on
    // the next request by itself.
    global $wp_rewrite;
    $wp_rewrite->set_permalink_structure('/%postname%/');
    flush_rewrite_rules();
    $credentials = array();
    $admin = get_user_by('login', 'wordpresshx_admin');
    $users = array(
        'administrator' => $admin === false ? 0 : $admin->ID,
    );
    foreach (array(
        'editor' => 'editor',
        'writer' => 'contributor',
        'other' => 'contributor',
        'subscriber' => 'subscriber',
    ) as $name => $role) {
        $login = 'wordpresshx_' . $name;
        $user_id = wp_insert_user(array(
            'user_login' => $login,
            'user_pass' => wp_generate_password(24),
            'user_email' => $login . '@example.invalid',
            'role' => $role,
        ));
        if (is_wp_error($user_id)) {
            fwrite(STDERR, $user_id->get_error_message() . "\n");
            exit(1);
        }
        $users[$name] = $user_id;
    }
    foreach ($users as $name => $user_id) {
        $created = WP_Application_Passwords::create_new_application_password($user_id, array('name' => 'wordpresshx-content-lane'));
        if (is_wp_error($created)) {
            fwrite(STDERR, $created->get_error_message() . "\n");
            exit(1);
        }
        $user = get_userdata($user_id);
        $credentials[$name] = array(
            'id' => $user_id,
            'login' => $user->user_login,
            'password' => $created[0],
            'roles' => array_values($user->roles),
        );
    }
    echo wp_json_encode($credentials, JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ($mode === 'registered') {
    $bridge = $argv[2];
    $object = get_post_type_object($post_type);
    $registered = get_registered_meta_keys('post', $post_type);
    $meta = array();
    foreach ($keys as $key) {
        $args = $registered[$key] ?? null;
        $meta[$key] = $args === null ? null : array(
            'type' => $args['type'],
            'label' => $args['label'],
            'single' => $args['single'],
            'default' => $args['default'],
            'showInRest' => $args['show_in_rest'],
            'sanitize' => has_filter("sanitize_post_meta_{$key}_for_{$post_type}", $args['sanitize_callback']),
            'auth' => has_filter("auth_post_meta_{$key}_for_{$post_type}", $args['auth_callback']),
            'protected' => is_protected_meta($key, 'post'),
        );
    }
    $labels = $object === null ? null : get_object_vars($object->labels);
    $registered_taxonomies = array();
    foreach ($taxonomies as $taxonomy) {
        $tax = get_taxonomy($taxonomy);
        $tax_labels = $tax === false ? null : get_object_vars($tax->labels);
        $registered_taxonomies[$taxonomy] = $tax === false ? null : array(
            'objectType' => $tax->object_type,
            'public' => $tax->public,
            'hierarchical' => $tax->hierarchical,
            'showInRest' => $tax->show_in_rest,
            'restBase' => $tax->rest_base,
            'showAdminColumn' => $tax->show_admin_column,
            'queryVar' => $tax->query_var,
            'rewrite' => $tax->rewrite,
            'cap' => get_object_vars($tax->cap),
            'labels' => array(
                'name' => $tax_labels['name'],
                'singular_name' => $tax_labels['singular_name'],
                'parent_item' => $tax_labels['parent_item'],
                'separate_items_with_commas' => $tax_labels['separate_items_with_commas'],
                'back_to_items' => $tax_labels['back_to_items'],
                'menu_name' => $tax_labels['menu_name'],
                'template_name' => $tax_labels['template_name'],
            ),
        );
    }
    // The priority and accepted_args of one of the bridge's callbacks on a hook, or null.
    $accepted = static function (string $hook, string $method) use ($bridge): ?array {
        global $wp_filter;
        foreach (isset($wp_filter[$hook]) ? $wp_filter[$hook]->callbacks : array() as $priority => $callbacks) {
            foreach ($callbacks as $callback) {
                if ($callback['function'] === array($bridge, $method)) {
                    return array($priority, $callback['accepted_args']);
                }
            }
        }
        return null;
    };
    // The plugin's callbacks on init at priority 10, in the order WordPress runs them.
    $init_order = array();
    global $wp_filter;
    foreach ($wp_filter['init']->callbacks[10] ?? array() as $callback) {
        $function = $callback['function'];
        if (is_array($function) && $function[0] === $bridge) {
            $init_order[] = $function[1];
        }
    }
    echo wp_json_encode(array(
        'wordpressVersion' => get_bloginfo('version'),
        'registration' => has_action('init', array($bridge, 'register_post_types')),
        'taxonomyRegistration' => has_action('init', array($bridge, 'register_taxonomies')),
        'initOrder' => $init_order,
        'saveHook' => has_action("save_post_{$post_type}", array($bridge, 'countSave')),
        'postSaveHook' => has_action('save_post_post', array($bridge, 'countSave')),
        'noteSave' => $accepted("save_post_{$post_type}", 'noteSave'),
        'noteRestSave' => $accepted("rest_after_insert_{$post_type}", 'noteRestSave'),
        'noteAfterSave' => $accepted('wp_after_insert_post', 'noteAfterSave'),
        'notePostSave' => $accepted('wp_after_insert_post', 'notePostSave'),
        'countAfterSave' => $accepted('wp_after_insert_post', 'countAfterSave'),
        'countAnySave' => $accepted('wp_after_insert_post', 'countAnySave'),
        // Not on the per-type save actions: WordPress has no per-type wp_after_insert_post.
        'afterSaveOnTypeHooks' => $accepted("save_post_{$post_type}", 'noteAfterSave') !== null
            || $accepted("rest_after_insert_{$post_type}", 'noteAfterSave') !== null
            || $accepted('save_post_post', 'notePostSave') !== null,
        'restUnchanged' => $accepted("rest_pre_insert_{$post_type}", "meta_rest_unchanged_{$post_type}"),
        'postType' => $object === null ? null : array(
            'public' => $object->public,
            'hierarchical' => $object->hierarchical,
            'showInRest' => $object->show_in_rest,
            'restBase' => $object->rest_base,
            'hasArchive' => $object->has_archive,
            'rewrite' => $object->rewrite,
            'menuIcon' => $object->menu_icon,
            'capabilityType' => $object->capability_type,
            'mapMetaCap' => $object->map_meta_cap,
            'supports' => array_keys(get_all_post_type_supports($post_type)),
            'labels' => array(
                'name' => $labels['name'],
                'singular_name' => $labels['singular_name'],
                'add_new_item' => $labels['add_new_item'],
                'not_found' => $labels['not_found'],
                'all_items' => $labels['all_items'],
                'menu_name' => $labels['menu_name'],
            ),
        ),
        'meta' => $meta,
        'taxonomies' => $registered_taxonomies,
        'taskTaxonomies' => get_object_taxonomies($post_type),
        'postHasTopic' => is_object_in_taxonomy('post', 'task_board_topic'),
        'postHasLabel' => is_object_in_taxonomy('post', 'task_board_label'),
    ), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ($mode === 'rules') {
    $rules = get_option('rewrite_rules');
    $result = array(
        'permalinkStructure' => get_option('permalink_structure'),
        'stored' => is_array($rules),
    );
    foreach ($prefixes as $name => $prefix) {
        $owned = array();
        foreach (is_array($rules) ? $rules : array() as $pattern => $query) {
            if (strpos($pattern, $prefix) === 0) {
                $owned[$pattern] = $query;
            }
        }
        $result[$name] = $owned;
    }
    echo wp_json_encode($result, JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ($mode === 'phpsave') {
    wp_set_current_user((int) $argv[2]);
    $id = wp_insert_post(array(
        'post_type' => $post_type,
        'post_status' => 'publish',
        'post_title' => 'Imported',
        'meta_input' => array('_task_board_due' => '2027-03-01'),
    ), true);
    if (is_wp_error($id)) {
        fwrite(STDERR, $id->get_error_message() . "\n");
        exit(1);
    }
    $created = get_the_title($id);
    wp_update_post(array('ID' => $id, 'post_title' => 'Imported again'));
    $updated = get_the_title($id);
    // What the block editor's Add New does before the editor opens: an auto-draft, saved at once.
    require_once ABSPATH . 'wp-admin/includes/post.php';
    $draft = get_default_post_to_edit($post_type, true);
    $auto_draft = array(get_post_status($draft->ID), get_the_title($draft->ID));
    $post_id = wp_insert_post(array('post_type' => 'post', 'post_status' => 'publish', 'post_title' => 'Imported post'), true);
    if (is_wp_error($post_id)) {
        fwrite(STDERR, $post_id->get_error_message() . "\n");
        exit(1);
    }
    echo wp_json_encode(array(
        'created' => $created,
        'updated' => $updated,
        'autoDraft' => $auto_draft,
        'post' => get_the_title($post_id),
    ), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ($mode === 'tasks') {
    $tasks = array();
    foreach (get_posts(array('post_type' => $post_type, 'title' => $argv[2], 'post_status' => 'any', 'numberposts' => 2)) as $task) {
        $tasks[] = array('id' => $task->ID, 'status' => $task->post_status, 'author' => (int) $task->post_author);
    }
    echo wp_json_encode($tasks), "\n";
    exit(0);
}

if ($mode === 'stored') {
    $post_id = (int) $argv[2];
    $values = array();
    foreach ($keys as $key) {
        $values[$key] = array('rows' => get_metadata_raw('post', $post_id, $key), 'reads' => get_post_meta($post_id, $key, true));
    }
    echo wp_json_encode($values, JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ($mode === 'content') {
    global $wpdb;
    $rows = array();
    foreach ($wpdb->get_results("SELECT * FROM {$wpdb->posts} WHERE post_type <> 'revision' ORDER BY ID", ARRAY_A) as $row) {
        $id = (int) $row['ID'];
        $rows[$id] = array(
            'post' => $row,
            'terms' => wp_get_object_terms($id, $taxonomies, array('fields' => 'ids')),
            'meta' => get_post_meta($id),
        );
    }
    echo wp_json_encode(array('posts' => count($rows), 'digest' => md5(serialize($rows)))), "\n";
    exit(0);
}

if ($mode === 'hostile') {
    // The reports of the values that are not of the meta's type; the direct mode checks their text.
    add_filter('doing_it_wrong_trigger_error', '__return_false');
    $cases = json_decode((string) file_get_contents($argv[3]), true, 512, JSON_THROW_ON_ERROR);
    $rows = array();
    foreach ($cases['drafts'] as $draft_id) {
        $rows[] = get_metadata_raw('post', $draft_id, '_task_board_due', true);
    }
    foreach ($cases['writes'] as $write) {
        $draft_id = wp_insert_post(array('post_type' => $post_type, 'post_status' => 'draft', 'post_title' => 'Hostile', 'post_author' => (int) $argv[2]), true);
        if (is_wp_error($draft_id)) {
            fwrite(STDERR, $draft_id->get_error_message() . "\n");
            exit(1);
        }
        // update_post_meta() removes one level of slashes, so its documentation asks callers to add one.
        update_post_meta($draft_id, $write[0], wp_slash($write[1]));
        $rows[] = get_metadata_raw('post', $draft_id, $write[0], true);
    }
    echo wp_json_encode($rows, JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR), "\n";
    exit(0);
}

if ($mode === 'direct') {
    $post_id = (int) $argv[2];
    $wrong = array();
    add_action('doing_it_wrong_run', static function ($function, $message, $version) use (&$wrong): void {
        $wrong[] = array('function' => $function, 'message' => $message);
    }, 10, 3);
    add_filter('doing_it_wrong_trigger_error', '__return_false');
    $stored = static function (string $key) use ($post_id) {
        $raw = get_metadata_raw('post', $post_id, $key, true);
        return array('raw' => $raw, 'type' => gettype($raw));
    };
    // Each write is one that other PHP code could make on a post without the
    // key: add_post_meta() passes the value through sanitize_meta() once. The
    // stored row shows what the generated sanitize callback let through.
    $writes = array(
        'dueText' => array('_task_board_due', "  2027-01-15\t"),
        'dueArray' => array('_task_board_due', array('2027')),
        'dueNumber' => array('_task_board_due', 2027),
        'doneTrue' => array('_task_board_done', true),
        'doneStoredOne' => array('_task_board_done', '1'),
        'doneZeroText' => array('_task_board_done', '0'),
        'doneFalse' => array('_task_board_done', false),
        'doneYes' => array('_task_board_done', 'yes'),
        'doneNull' => array('_task_board_done', null),
        'doneArray' => array('_task_board_done', array(true)),
        'estimateInt' => array('_task_board_estimate', 8),
        'estimateText' => array('_task_board_estimate', '13'),
        'estimateNegativeText' => array('_task_board_estimate', '-3'),
        'estimateUnknown' => array('_task_board_estimate', -1),
        'estimateUnknownText' => array('_task_board_estimate', '-1'),
        'estimatePadded' => array('_task_board_estimate', '013'),
        'estimateWide' => array('_task_board_estimate', 4294967296),
        'estimateFloat' => array('_task_board_estimate', 2.5),
        'estimateNull' => array('_task_board_estimate', null),
        'estimateArray' => array('_task_board_estimate', array(8)),
        'estimateTrue' => array('_task_board_estimate', true),
    );
    $results = array();
    foreach ($writes as $name => $write) {
        $wrong = array();
        delete_post_meta($post_id, $write[0]);
        $added = add_post_meta($post_id, $write[0], $write[1], true);
        $results[$name] = array('added' => $added !== false, 'stored' => $stored($write[0]), 'doingItWrong' => $wrong);
    }
    // update_post_meta() on a stored row also passes the value through once.
    $wrong = array();
    delete_post_meta($post_id, '_task_board_estimate');
    add_post_meta($post_id, '_task_board_estimate', 21, true);
    update_post_meta($post_id, '_task_board_estimate', 'lots');
    $results['estimateUpdatedWrong'] = array('added' => true, 'stored' => $stored('_task_board_estimate'), 'doingItWrong' => $wrong);
    delete_post_meta($post_id, '_task_board_estimate');
    // Who may write each meta value of the post, as map_meta_cap decides for
    // the REST API: the post's author is wordpresshx_writer.
    $can = array();
    foreach (array('wordpresshx_admin', 'wordpresshx_editor', 'wordpresshx_writer', 'wordpresshx_other', 'wordpresshx_subscriber') as $login) {
        $user = get_user_by('login', $login);
        foreach ($keys as $key) {
            foreach (array('add_post_meta', 'edit_post_meta', 'delete_post_meta') as $cap) {
                $can[$login][$key][$cap] = user_can($user, $cap, $post_id, $key);
            }
        }
    }
    // The auth callbacks, through the filter that map_meta_cap applies, with
    // what WordPress allowed so far set both ways.
    $filters = array();
    foreach (array('wordpresshx_admin', 'wordpresshx_editor', 'wordpresshx_writer', 'wordpresshx_other', 'wordpresshx_subscriber', 'visitor') as $login) {
        $user = get_user_by('login', $login);
        $user_id = $user === false ? 0 : $user->ID;
        foreach ($keys as $key) {
            foreach (array('allowedSoFar' => true, 'refusedSoFar' => false) as $case => $allowed) {
                $filters[$login][$key][$case] = apply_filters("auth_post_meta_{$key}_for_{$post_type}", $allowed, $key, $post_id, $user_id, 'edit_post_meta', array());
            }
        }
    }
    echo wp_json_encode(array('writes' => $results, 'can' => $can, 'filters' => $filters), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

require_once ABSPATH . 'wp-admin/includes/plugin.php';
$plugin = $argv[2];
deactivate_plugins(array($plugin));
$rules = get_option('rewrite_rules');
$remaining = array();
foreach ($prefixes as $name => $prefix) {
    $remaining[$name] = array();
    foreach (is_array($rules) ? $rules : array() as $pattern => $query) {
        if (strpos($pattern, $prefix) === 0) {
            $remaining[$name][] = $pattern;
        }
    }
}
$exist = array();
foreach ($taxonomies as $taxonomy) {
    $exist[$taxonomy] = taxonomy_exists($taxonomy);
}
echo wp_json_encode(array(
    'active' => is_plugin_active($plugin),
    'postTypeExists' => post_type_exists($post_type),
    'taxonomiesExist' => $exist,
    'rules' => $remaining,
), JSON_UNESCAPED_SLASHES), "\n";
