<?php

declare(strict_types=1);

// Seed the posts, terms and post meta that scripts/scaffold/test-plugin-queries.py
// reads through a generated plugin's routes, and run the same queries written by
// hand with WordPress's own WP_Query, as a plugin written in PHP would.
//
//   prepare                  pretty permalinks; users with application passwords;
//                            the posts that a new site has are removed
//   seed                     the posts, terms and meta, after the plugin is active
//   oracle <case> <login>    one query of the lane, written by hand, run as that
//                            user (or as a visitor for "visitor")
//   render <topic>           the plugin's block task-board/recent for the topic with
//                            that slug, as do_blocks renders it for a visitor
//   cards                    the plugin's block task-board/cards the same way, and
//                            the <img> of Alpha's featured image from WordPress
//   children <id>            twelve pages below the page with that ID, by title
//
// Each mode prints one JSON document.

if ($argc < 2 || !in_array($argv[1], array('prepare', 'seed', 'oracle', 'render', 'cards', 'children'), true)) {
    fwrite(STDERR, "usage: plugin-queries-wordpress.php prepare|seed|oracle <case> <login>|render <topic>|cards|children <id>\n");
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

function wordpresshx_fail(string $message): void
{
    fwrite(STDERR, $message . "\n");
    exit(1);
}

if ($mode === 'prepare') {
    global $wp_rewrite;
    $wp_rewrite->set_permalink_structure('/%postname%/');
    flush_rewrite_rules();
    // Six hours behind UTC in January, so that a post's GMT date differs from its local one.
    update_option('timezone_string', 'America/Chicago');
    // A new site's "Hello world!" post and "Sample Page", so that the lane's own posts are all there is.
    foreach (get_posts(array('post_type' => 'any', 'post_status' => 'any', 'numberposts' => -1)) as $post) {
        wp_delete_post($post->ID, true);
    }
    $admin = get_user_by('login', 'wordpresshx_admin');
    $users = array('administrator' => $admin === false ? 0 : $admin->ID);
    foreach (array('editor' => 'editor', 'author' => 'author', 'other' => 'author', 'subscriber' => 'subscriber') as $name => $role) {
        $login = 'wordpresshx_' . $name;
        $user_id = wp_insert_user(array(
            'user_login' => $login,
            'user_pass' => wp_generate_password(24),
            'user_email' => $login . '@example.invalid',
            'display_name' => 'The ' . $name,
            'role' => $role,
        ));
        if (is_wp_error($user_id)) {
            wordpresshx_fail($user_id->get_error_message());
        }
        $users[$name] = $user_id;
    }
    $credentials = array();
    foreach ($users as $name => $user_id) {
        $created = WP_Application_Passwords::create_new_application_password($user_id, array('name' => 'wordpresshx-queries-lane'));
        if (is_wp_error($created)) {
            wordpresshx_fail($created->get_error_message());
        }
        $user = get_userdata($user_id);
        $credentials[$name] = array('id' => $user_id, 'login' => $user->user_login, 'password' => $created[0]);
    }
    echo wp_json_encode($credentials, JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ($mode === 'seed') {
    global $wpdb;
    $user = static function (string $name): int {
        if ($name === 'nobody') {
            // A post without an author, as an import or WP-CLI can leave one.
            return 0;
        }
        if ($name === 'deleted') {
            // The ID of a user who was deleted outside WordPress, which keeps the posts.
            return 987654;
        }
        // The administrator that install.php creates is wordpresshx_admin.
        $found = get_user_by('login', 'wordpresshx_' . ($name === 'administrator' ? 'admin' : $name));
        if ($found === false) {
            wordpresshx_fail("no user {$name}");
        }
        return $found->ID;
    };
    $term = static function (string $name, string $taxonomy, int $parent = 0): int {
        $created = wp_insert_term($name, $taxonomy, array('parent' => $parent));
        if (is_wp_error($created)) {
            wordpresshx_fail($created->get_error_message());
        }
        return (int) $created['term_id'];
    };
    $kitchen = $term('Kitchen & bath', 'task_board_topic');
    $sink = $term('Sink', 'task_board_topic', $kitchen);
    $garden = $term('Garden', 'task_board_topic');
    $urgent = $term('Urgent', 'task_board_label');
    // Each post: title, post type, status, author, local date, menu order, password, and its terms.
    $posts = array(
        array('Alpha', $post_type, 'publish', 'administrator', '2026-01-01 10:00:00', 3, '', array('task_board_topic' => array($kitchen), 'task_board_label' => array($urgent))),
        array('beta', $post_type, 'publish', 'author', '2026-01-02 10:00:00', 1, '', array('task_board_topic' => array($sink))),
        array('Gamma', $post_type, 'publish', 'other', '2026-01-03 10:00:00', 2, '', array('task_board_topic' => array($garden))),
        // The date of Gamma: the order of the two comes from their ids.
        array('Delta', $post_type, 'publish', 'deleted', '2026-01-03 10:00:00', 2, '', array()),
        array('Epsilon', $post_type, 'publish', 'nobody', '2026-01-04 10:00:00', 0, '', array()),
        array('Zeta draft', $post_type, 'draft', 'author', '2026-01-05 10:00:00', 0, '', array('task_board_topic' => array($kitchen))),
        array('Mu draft', $post_type, 'draft', 'other', '2026-01-05 11:00:00', 0, '', array()),
        array('Nu orphan', $post_type, 'draft', 'nobody', '2026-01-05 12:00:00', 0, '', array()),
        array('Eta private', $post_type, 'private', 'other', '2026-01-06 10:00:00', 0, '', array()),
        array('Theta pending', $post_type, 'pending', 'author', '2026-01-07 10:00:00', 0, '', array()),
        array('Iota future', $post_type, 'future', 'administrator', '2030-01-01 10:00:00', 0, '', array()),
        array('Kappa trash', $post_type, 'trash', 'administrator', '2026-01-08 10:00:00', 0, '', array()),
        array('Lambda secret', $post_type, 'publish', 'administrator', '2026-01-09 10:00:00', 0, 'open sesame', array()),
        array('News post', 'post', 'publish', 'administrator', '2026-01-10 10:00:00', 0, '', array('task_board_topic' => array($kitchen))),
        array('Other post', 'post', 'publish', 'administrator', '2026-01-11 10:00:00', 0, '', array()),
        array('About page', 'page', 'publish', 'administrator', '2026-01-12 10:00:00', 0, '', array()),
    );
    $ids = array();
    foreach ($posts as $post) {
        list($title, $type, $status, $author, $date, $menu_order, $password, $terms) = $post;
        $id = wp_insert_post(array(
            'post_title' => $title,
            'post_type' => $type,
            'post_status' => $status,
            'post_author' => $user($author),
            'post_date' => $date,
            'menu_order' => $menu_order,
            'post_password' => $password,
            'post_content' => 'The text of ' . $title . '.',
            'post_excerpt' => $title === 'Alpha' ? 'Own <b>words</b>' : '',
            'tax_input' => array(),
        ), true);
        if (is_wp_error($id)) {
            wordpresshx_fail($id->get_error_message());
        }
        foreach ($terms as $taxonomy => $term_ids) {
            $set = wp_set_object_terms($id, $term_ids, $taxonomy);
            if (is_wp_error($set)) {
                wordpresshx_fail($set->get_error_message());
            }
        }
        $ids[$title] = $id;
    }
    // Pages below others: title, status, parent, menu order, day.
    foreach (array(
        array('History page', 'publish', 'About page', 1, 13),
        array('Team page', 'publish', 'About page', 2, 14),
        array('Hidden page', 'draft', '', 0, 15),
        array('Orphan page', 'publish', 'Hidden page', 0, 16),
    ) as $page) {
        $ids[$page[0]] = wp_insert_post(array(
            'post_title' => $page[0],
            'post_type' => 'page',
            'post_status' => $page[1],
            'post_parent' => $page[2] === '' ? 0 : $ids[$page[2]],
            'menu_order' => $page[3],
            'post_date' => '2026-01-' . $page[4] . ' 10:00:00',
        ));
    }
    // The files of the media library as WordPress records them after an upload; no request reads the files themselves.
    $jam = wp_insert_attachment(array('post_title' => 'Jam', 'post_mime_type' => 'image/jpeg'), '2026/01/jam.jpg');
    wp_update_attachment_metadata($jam, array(
        'width' => 1600,
        'height' => 1067,
        'file' => '2026/01/jam.jpg',
        'sizes' => array(
            'medium' => array('file' => 'jam-300x200.jpg', 'width' => 300, 'height' => 200, 'mime-type' => 'image/jpeg'),
            'large' => array('file' => 'jam-1024x683.jpg', 'width' => 1024, 'height' => 683, 'mime-type' => 'image/jpeg'),
        ),
    ));
    update_post_meta($jam, '_wp_attachment_image_alt', 'A jar of jam');
    $menu = wp_insert_attachment(array('post_title' => 'Menu', 'post_mime_type' => 'application/pdf'), '2026/01/menu.pdf');
    foreach (array('Alpha' => $jam, 'Gamma' => $jam, 'beta' => $menu) as $title => $file) {
        // Not set_post_thumbnail, which refuses the PDF.
        update_post_meta($ids[$title], '_thumbnail_id', $file);
    }
    // Alpha was saved again on 20 January; WordPress would write the present time.
    $wpdb->update($wpdb->posts, array('post_modified' => '2026-01-20 10:00:00', 'post_modified_gmt' => '2026-01-20 16:00:00'), array('ID' => $ids['Alpha']));
    clean_post_cache($ids['Alpha']);
    // Meta through update_post_meta, which the generated sanitize callbacks store in their
    // canonical forms ('1' and '0' for a Bool, decimal text for an Int).
    $meta = array(
        'Alpha' => array('_task_board_due' => 'Monday', '_task_board_done' => true, '_task_board_estimate' => 5, 'task_pinned' => false),
        'beta' => array('_task_board_due' => 'monday', '_task_board_done' => false, '_task_board_estimate' => 2),
        'Delta' => array('_task_board_due' => 'Monday ', '_task_board_estimate' => 1),
        'Epsilon' => array('_task_board_due' => 'Tuesday'),
        'Zeta draft' => array('_task_board_due' => 'Draft', '_task_board_done' => true, '_task_board_estimate' => 8),
    );
    foreach ($meta as $title => $values) {
        foreach ($values as $key => $value) {
            if (update_post_meta($ids[$title], $key, $value) === false) {
                wordpresshx_fail("update_post_meta {$title} {$key}");
            }
        }
    }
    // Rows that other code stores without the sanitize callbacks, such as a plugin active before this
    // one or an import: '' for false, a second due row, and values the read takes as the defaults.
    foreach (array(
        array('Delta', '_task_board_done', ''),
        array('Epsilon', '_task_board_due', 'Monday'),
        array('Epsilon', '_task_board_done', 'yes'),
        array('Epsilon', '_task_board_estimate', '042'),
    ) as $row) {
        $inserted = $wpdb->insert($wpdb->postmeta, array('post_id' => $ids[$row[0]], 'meta_key' => $row[1], 'meta_value' => $row[2]));
        if ($inserted !== 1) {
            wordpresshx_fail("insert {$row[0]} {$row[1]}");
        }
        wp_cache_delete($ids[$row[0]], 'post_meta');
    }
    echo wp_json_encode(
        array(
            'ids' => $ids,
            'image' => $jam,
            'terms' => array('kitchen' => $kitchen, 'sink' => $sink, 'garden' => $garden, 'urgent' => $urgent),
            'home' => home_url(),
            'storedRows' => (int) $wpdb->get_var(
                $wpdb->prepare("SELECT COUNT(*) FROM {$wpdb->postmeta} WHERE meta_key LIKE %s", $wpdb->esc_like('_task_board_') . '%')
            ),
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

if ($mode === 'render') {
    // The block as a post's content holds it; WordPress parses it and calls the block's render callback.
    $markup = '<!-- wp:task-board/recent ' . wp_json_encode(array('topic' => $argv[2] ?? '')) . ' /-->';
    echo wp_json_encode(array('html' => do_blocks($markup)), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ($mode === 'children') {
    $children = array();
    foreach (range(1, 12) as $number) {
        $title = sprintf('Child %02d', $number);
        $children[$title] = wp_insert_post(array(
            'post_title' => $title,
            'post_type' => 'page',
            'post_status' => 'publish',
            'post_parent' => (int) ($argv[2] ?? 0),
            // The first is the last by its menu order.
            'menu_order' => 20 - $number,
        ));
    }
    echo wp_json_encode($children), "\n";
    exit(0);
}

if ($mode === 'cards') {
    $alpha = get_page_by_path('alpha', OBJECT, $post_type);
    echo wp_json_encode(
        array('html' => do_blocks('<!-- wp:task-board/cards /-->'), 'image' => get_the_post_thumbnail($alpha, 'medium')),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

// oracle: the lane's queries as a PHP plugin would write them by hand. The posts a user may not read
// are left out as the core REST API's posts controller leaves them out (check_read_permission is
// current_user_can('read_post') for these statuses).
$case = $argv[2] ?? '';
$login = $argv[3] ?? '';
if ($login !== 'visitor') {
    $found = get_user_by('login', $login);
    if ($found === false) {
        wordpresshx_fail("no user {$login}");
    }
    wp_set_current_user($found->ID);
}
$base = array(
    'post_type' => $post_type,
    'post_status' => 'publish',
    'posts_per_page' => 10,
    'paged' => 1,
    'orderby' => array('date' => 'DESC', 'ID' => 'DESC'),
    'ignore_sticky_posts' => true,
);
$done_false = array(
    'relation' => 'OR',
    array('key' => '_task_board_done', 'value' => array('0', ''), 'compare' => 'IN', 'type' => 'BINARY'),
    array('key' => '_task_board_done', 'compare' => 'NOT EXISTS'),
);
$cases = array(
    'default' => $base,
    'title' => array_merge($base, array('orderby' => array('title' => 'ASC', 'ID' => 'ASC'))),
    'menu order' => array_merge($base, array('orderby' => array('menu_order' => 'ASC', 'ID' => 'ASC'))),
    'modified' => array_merge($base, array('orderby' => array('modified' => 'DESC', 'ID' => 'DESC'))),
    'page 2' => array_merge($base, array('posts_per_page' => 2, 'paged' => 2)),
    'page 4' => array_merge($base, array('posts_per_page' => 2, 'paged' => 4)),
    'search' => array_merge($base, array('s' => 'secret')),
    'kitchen' => array_merge($base, array('tax_query' => array(array('taxonomy' => 'task_board_topic', 'field' => 'slug', 'terms' => array('kitchen-bath'))))),
    'sink' => array_merge($base, array('tax_query' => array(array('taxonomy' => 'task_board_topic', 'field' => 'slug', 'terms' => array('sink'))))),
    'due Monday' => array_merge($base, array('meta_query' => array(array('key' => '_task_board_due', 'value' => array('Monday'), 'compare' => 'IN', 'type' => 'BINARY')))),
    'due empty' => array_merge($base, array('meta_query' => array(
        'relation' => 'OR',
        array('key' => '_task_board_due', 'value' => array(''), 'compare' => 'IN', 'type' => 'BINARY'),
        array('key' => '_task_board_due', 'compare' => 'NOT EXISTS'),
    ))),
    'done false' => array_merge($base, array('meta_query' => $done_false)),
    'done true' => array_merge($base, array('meta_query' => array(array('key' => '_task_board_done', 'value' => array('1'), 'compare' => 'IN', 'type' => 'BINARY')))),
    'estimate 1' => array_merge($base, array('meta_query' => array(
        'relation' => 'OR',
        array('key' => '_task_board_estimate', 'value' => array('1'), 'compare' => 'IN', 'type' => 'BINARY'),
        array('key' => '_task_board_estimate', 'compare' => 'NOT EXISTS'),
    ))),
    'estimate 5' => array_merge($base, array('meta_query' => array(array('key' => '_task_board_estimate', 'value' => array('5'), 'compare' => 'IN', 'type' => 'BINARY')))),
    'pinned true' => array_merge($base, array('meta_query' => array(
        'relation' => 'OR',
        array('key' => 'task_pinned', 'value' => array('1'), 'compare' => 'IN', 'type' => 'BINARY'),
        array('key' => 'task_pinned', 'compare' => 'NOT EXISTS'),
    ))),
    'pinned false' => array_merge($base, array('meta_query' => array(array('key' => 'task_pinned', 'value' => array('0', ''), 'compare' => 'IN', 'type' => 'BINARY')))),
    'draft' => array_merge($base, array('post_status' => 'draft', 'perm' => 'editable')),
    'private' => array_merge($base, array('post_status' => 'private', 'perm' => 'readable')),
    'pending' => array_merge($base, array('post_status' => 'pending', 'perm' => 'editable')),
    'future' => array_merge($base, array('post_status' => 'future', 'perm' => 'editable')),
    'kitchen done title' => array_merge($base, array(
        'orderby' => array('title' => 'ASC', 'ID' => 'ASC'),
        'tax_query' => array(array('taxonomy' => 'task_board_topic', 'field' => 'slug', 'terms' => array('kitchen-bath'))),
        'meta_query' => array(array('key' => '_task_board_done', 'value' => array('1'), 'compare' => 'IN', 'type' => 'BINARY')),
    )),
    'posts kitchen' => array_merge($base, array(
        'post_type' => 'post',
        'tax_query' => array(array('taxonomy' => 'task_board_topic', 'field' => 'slug', 'terms' => array('kitchen-bath'))),
    )),
    'posts' => array_merge($base, array('post_type' => 'post')),
    'pages' => array_merge($base, array('post_type' => 'page')),
);
if (!isset($cases[$case])) {
    wordpresshx_fail("no oracle case {$case}");
}
$args = $cases[$case];
$query = new WP_Query($args);
$total = (int) $query->found_posts;
if ($total < 1 && $args['paged'] > 1) {
    // WP_Query counts nothing for an empty page; count again without it, as WP_REST_Posts_Controller::get_items does.
    $count_args = $args;
    unset($count_args['paged']);
    $count = new WP_Query(array_merge($count_args, array('fields' => 'ids', 'posts_per_page' => 1, 'update_post_meta_cache' => false, 'update_post_term_cache' => false)));
    $total = (int) $count->found_posts;
}
$titles = array();
foreach ($query->posts as $post) {
    if ($post->post_status === 'publish' || current_user_can('read_post', $post->ID)) {
        $titles[] = $post->post_title;
    }
}
echo wp_json_encode(
    array('titles' => $titles, 'total' => $total, 'pages' => (int) ceil($total / $args['posts_per_page']), 'wpMaxNumPages' => (int) $query->max_num_pages),
    JSON_UNESCAPED_SLASHES
), "\n";
