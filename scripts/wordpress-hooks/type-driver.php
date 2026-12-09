<?php

declare(strict_types=1);

// Drive WordPress 7.0 core code paths as an administrator, inside the WordPress
// container, so that type-recorder.php sees the arguments core passes to its
// hooks:
//
//   type-driver.php
//
// Posts, revisions, meta (with update_metadata_by_mid), terms and their
// relationships and counts, comments (new, duplicate, moderation, spam and
// notifications), users and user meta, options and transients, an
// attachment, a menu, links, cron, REST reads and writes, a sign-on, the
// admin Ajax handlers that read $_POST, archives and the calendar, an author
// box, and the Media Library's Attach action with $_REQUEST strings. Each step is ordinary API use; a
// step that throws is reported instead of ending the run. Mail is not sent.

$_SERVER['HTTP_HOST'] = 'wordpress-mariadb';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['REMOTE_ADDR'] = '127.0.0.1';
$_SERVER['HTTP_USER_AGENT'] = 'wordpresshx-type-driver';
$_SERVER['SERVER_NAME'] = 'wordpress-mariadb';
$_SERVER['SERVER_PORT'] = '80';

require_once '/var/www/html/wp-load.php';
require_once ABSPATH . 'wp-admin/includes/admin.php';
require_once ABSPATH . 'wp-admin/includes/ajax-actions.php';
ini_set('display_errors', '0');

add_filter('pre_wp_mail', '__return_true');
// wp_die() in an Ajax handler or elsewhere ends the step, not the run.
$die = static function (): callable {
    return static function ($message = ''): void {
        throw new RuntimeException('wp_die: ' . (is_string($message) ? substr(wp_strip_all_tags($message), 0, 120) : gettype($message)));
    };
};
add_filter('wp_die_handler', $die);
add_filter('wp_die_ajax_handler', $die);
add_filter('wp_die_json_handler', $die);

$admin = get_user_by('login', 'wordpresshx_admin');
wp_set_current_user($admin->ID);

// Names carry a suffix of this run, so the driver can run twice on one site.
$run = substr(md5(uniqid('', true)), 0, 6);
$state = array();
$steps = array(
    'posts' => static function () use (&$state, $run): void {
        $id = wp_insert_post(array('post_title' => 'Typed hooks', 'post_content' => 'First draft.', 'post_status' => 'draft', 'post_author' => get_current_user_id()), true);
        wp_update_post(array('ID' => $id, 'post_status' => 'publish', 'post_content' => 'Published text with <!--more--> more.'));
        wp_update_post(array('ID' => $id, 'post_content' => 'Second revision.'));
        stick_post($id);
        unstick_post($id);
        $page = wp_insert_post(array('post_title' => 'A page', 'post_type' => 'page', 'post_status' => 'publish', 'post_parent' => 0));
        wp_insert_post(array('post_title' => 'Child page', 'post_type' => 'page', 'post_status' => 'publish', 'post_parent' => $page));
        $state['post'] = $id;
        $state['page'] = $page;
    },
    'meta' => static function () use (&$state, $run): void {
        $id = $state['post'];
        add_post_meta($id, 'typed_key', 'one');
        update_post_meta($id, 'typed_key', 'two');
        $mid = add_post_meta($id, 'typed_other', 'x');
        update_metadata_by_mid('post', $mid, 'y');
        delete_metadata_by_mid('post', $mid);
        delete_post_meta($id, 'typed_key');
        get_post_meta($id);
    },
    'terms' => static function () use (&$state, $run): void {
        $parent = wp_insert_term('Typed parent ' . $run, 'category');
        $child = wp_insert_term('Typed child ' . $run, 'category', array('parent' => $parent['term_id']));
        // The admin forms pass their fields as submitted strings.
        wp_update_term($child['term_id'], 'category', array('name' => 'Typed child renamed ' . $run, 'parent' => (string) $parent['term_id']));
        wp_set_object_terms($state['post'], array('Alpha ' . $run, 'Beta ' . $run), 'post_tag');
        wp_set_post_categories($state['post'], array($child['term_id']));
        wp_remove_object_terms($state['post'], 'Beta ' . $run, 'post_tag');
        add_term_meta($child['term_id'], 'typed_term_key', 'v');
        update_term_meta($child['term_id'], 'typed_term_key', 'w');
        delete_term_meta($child['term_id'], 'typed_term_key');
        wp_update_term_count_now(array($child['term_taxonomy_id']), 'category');
        $doomed = wp_insert_term('Typed doomed ' . $run, 'post_tag');
        wp_delete_term($doomed['term_id'], 'post_tag');
        get_terms(array('taxonomy' => 'category', 'hide_empty' => false));
        $state['category'] = $child['term_id'];
    },
    'comments' => static function () use (&$state, $run): void {
        update_option('comments_notify', '1');
        update_option('moderation_notify', '1');
        update_option('comment_moderation', '1');
        $data = array('comment_post_ID' => $state['post'], 'comment_author' => 'Ann', 'comment_author_email' => 'ann@example.invalid', 'comment_author_url' => 'https://example.invalid', 'comment_content' => 'A first comment ' . $run . '.', 'comment_type' => 'comment');
        $first = wp_new_comment($data, true);
        $duplicate = wp_new_comment($data, true);
        $reply = wp_new_comment(array('comment_post_ID' => $state['post'], 'comment_author' => 'Bob', 'comment_author_email' => 'bob@example.invalid', 'comment_author_url' => '', 'comment_content' => 'A reply.', 'comment_parent' => $first, 'user_id' => get_current_user_id()), true);
        wp_set_comment_status($first, 'approve');
        wp_set_comment_status($first, 'hold');
        wp_spam_comment($reply);
        wp_unspam_comment($reply);
        wp_trash_comment($reply);
        wp_untrash_comment($reply);
        wp_update_comment(array('comment_ID' => $first, 'comment_content' => 'An edited comment.'));
        add_comment_meta($first, 'typed_comment_key', 'v');
        update_comment_meta($first, 'typed_comment_key', 'w');
        delete_comment_meta($first, 'typed_comment_key');
        get_comments(array('post_id' => $state['post']));
        wp_notify_postauthor($first);
        wp_notify_moderator($first);
        wp_delete_comment($reply, true);
        $state['comment'] = $first;
        $state['duplicate'] = is_wp_error($duplicate) ? $duplicate->get_error_code() : 'accepted';
    },
    'users' => static function () use (&$state, $run): void {
        $id = wp_insert_user(array('user_login' => 'typed_user_' . $run, 'user_pass' => 'typed-pass-1', 'user_email' => 'typed-' . $run . '@example.invalid', 'role' => 'author'));
        wp_update_user(array('ID' => $id, 'display_name' => 'Typed User', 'user_url' => 'https://example.invalid'));
        update_user_meta($id, 'typed_user_key', 'v');
        delete_user_meta($id, 'typed_user_key');
        $user = new WP_User($id);
        $user->set_role('editor');
        $user->add_cap('typed_capability');
        $user->remove_cap('typed_capability');
        wp_set_password('typed-pass-2', $id);
        $doomed = wp_insert_user(array('user_login' => 'typed_doomed_' . $run, 'user_pass' => 'typed-pass-3', 'user_email' => 'doomed-' . $run . '@example.invalid'));
        wp_delete_user($doomed, $id);
        get_users(array('role' => 'editor'));
        $state['user'] = $id;
    },
    'options' => static function () use ($run): void {
        add_option('typed_option', 'a');
        update_option('typed_option', 'b');
        get_option('typed_option');
        delete_option('typed_option');
        set_transient('typed_transient', 'v', 60);
        get_transient('typed_transient');
        delete_transient('typed_transient');
        update_option('blogdescription', 'Typed tagline');
        get_bloginfo('description');
    },
    'attachment' => static function () use (&$state, $run): void {
        $upload = wp_upload_dir();
        $image = imagecreatetruecolor(320, 200);
        $path = $upload['path'] . '/typed-hooks.png';
        imagepng($image, $path);
        $id = wp_insert_attachment(array('post_mime_type' => 'image/png', 'post_title' => 'Typed image', 'post_status' => 'inherit'), $path, $state['post']);
        wp_update_attachment_metadata($id, wp_generate_attachment_metadata($id, $path));
        wp_get_attachment_image($id, 'thumbnail');
        wp_get_attachment_url($id);
        set_post_thumbnail($state['post'], $id);
        delete_post_thumbnail($state['post']);
        wp_delete_attachment($id, true);
    },
    'menu' => static function () use (&$state, $run): void {
        $menu = wp_create_nav_menu('Typed menu ' . $run);
        wp_update_nav_menu_item($menu, 0, array('menu-item-title' => 'Home', 'menu-item-url' => home_url('/'), 'menu-item-status' => 'publish'));
        wp_update_nav_menu_item($menu, 0, array('menu-item-object-id' => $state['page'], 'menu-item-object' => 'page', 'menu-item-type' => 'post_type', 'menu-item-status' => 'publish'));
        wp_get_nav_menu_items($menu);
        wp_nav_menu(array('menu' => $menu, 'echo' => false));
        wp_update_nav_menu_object($menu, array('menu-name' => 'Typed menu renamed ' . $run));
        wp_delete_nav_menu($menu);
    },
    'links' => static function () use ($run): void {
        $id = wp_insert_link(array('link_name' => 'Typed link', 'link_url' => 'https://example.invalid'));
        wp_update_link(array('link_id' => $id, 'link_name' => 'Typed link renamed'));
        get_bookmarks();
        wp_delete_link($id);
    },
    'cron' => static function (): void {
        wp_schedule_single_event(time() + 3600, 'typed_single_event', array(1));
        wp_schedule_event(time() + 3600, 'hourly', 'typed_recurring_event');
        wp_next_scheduled('typed_recurring_event');
        wp_unschedule_event((int) wp_next_scheduled('typed_single_event', array(1)), 'typed_single_event', array(1));
        wp_clear_scheduled_hook('typed_recurring_event');
        wp_get_schedules();
    },
    'rest' => static function () use (&$state, $run): void {
        foreach (array('/wp/v2/posts', '/wp/v2/posts/' . $state['post'], '/wp/v2/pages', '/wp/v2/comments', '/wp/v2/users/me', '/wp/v2/categories', '/wp/v2/tags', '/wp/v2/media', '/wp/v2/types', '/wp/v2/settings', '/wp/v2/search', '/wp/v2/menus', '/wp/v2/block-types', '/wp/v2/templates', '/') as $route) {
            rest_do_request(new WP_REST_Request('GET', $route));
        }
        $create = new WP_REST_Request('POST', '/wp/v2/posts');
        $create->set_body_params(array('title' => 'From REST', 'content' => 'REST body', 'status' => 'publish'));
        $created = rest_do_request($create);
        $id = $created->get_data()['id'] ?? 0;
        $update = new WP_REST_Request('POST', '/wp/v2/posts/' . $id);
        $update->set_body_params(array('title' => 'From REST, edited'));
        rest_do_request($update);
        rest_do_request(new WP_REST_Request('DELETE', '/wp/v2/posts/' . $id));
        $comment = new WP_REST_Request('POST', '/wp/v2/comments');
        $comment->set_body_params(array('post' => $state['post'], 'content' => 'A REST comment.'));
        rest_do_request($comment);
    },
    'ajax' => static function () use (&$state, $run): void {
        // Admin Ajax handlers read $_POST as the browser submits it: strings.
        // They end with wp_die(), which the handler above turns into an exception.
        add_filter('wp_doing_ajax', '__return_true');
        $term = get_term($state['category'], 'category');
        $_POST = $_REQUEST = array('action' => 'inline-save-tax', 'taxonomy' => 'category', 'tax_type' => 'tag', 'tax_ID' => (string) $term->term_id, 'name' => 'Typed child inline ' . $run, 'slug' => 'typed-child-inline-' . $run, 'parent' => '0', '_inline_edit' => wp_create_nonce('taxinlineeditnonce'));
        try {
            ob_start();
            wp_ajax_inline_save_tax();
        } catch (RuntimeException $stop) {
        } finally {
            ob_end_clean();
        }
        $_POST = $_REQUEST = array('action' => 'add-tag', 'taxonomy' => 'category', 'post_type' => 'post', 'tag-name' => 'Typed ajax tag ' . $run, 'parent' => '-1', 'screen' => 'edit-category', '_wpnonce_add-tag' => wp_create_nonce('add-tag'));
        try {
            ob_start();
            wp_ajax_add_tag();
        } catch (RuntimeException $stop) {
        } finally {
            ob_end_clean();
        }
        $_POST = $_REQUEST = array('action' => 'replyto-comment', 'comment_post_ID' => (string) $state['post'], 'comment_ID' => (string) $state['comment'], 'content' => 'An admin reply.', '_ajax_nonce-replyto-comment' => wp_create_nonce('replyto-comment'));
        try {
            ob_start();
            wp_ajax_replyto_comment('replyto-comment');
        } catch (RuntimeException $stop) {
        } finally {
            ob_end_clean();
        }
        // Appearance > Menus > Add to Menu posts the selected menu's ID.
        $menu = wp_create_nav_menu('Typed ajax menu ' . $run);
        $_POST = $_REQUEST = array('action' => 'add-menu-item', 'menu' => (string) $menu, 'menu-settings-column-nonce' => wp_create_nonce('add-menu_item'), 'menu-item' => array(-1 => array('menu-item-type' => 'custom', 'menu-item-url' => home_url('/typed'), 'menu-item-title' => 'Typed ' . $run)));
        try {
            ob_start();
            wp_ajax_add_menu_item();
        } catch (RuntimeException $stop) {
        } finally {
            ob_end_clean();
        }
        wp_delete_nav_menu($menu);
        $_POST = $_REQUEST = array();
        remove_filter('wp_doing_ajax', '__return_true');
    },
    'sign-on' => static function () use ($run): void {
        $user = wp_signon(array('user_login' => 'typed_user_' . $run, 'user_password' => 'typed-pass-2', 'remember' => false), false);
        wp_signon(array('user_login' => 'typed_user_' . $run, 'user_password' => 'wrong', 'remember' => false), false);
        if ($user instanceof WP_User) {
            wp_set_current_user($user->ID);
            wp_logout();
        }
        wp_set_current_user(get_user_by('login', 'wordpresshx_admin')->ID);
    },
    'archives' => static function () use (&$state, $run): void {
        // An older post gives the archives and the calendar another month and year.
        wp_insert_post(array('post_title' => 'Older ' . $run, 'post_status' => 'publish', 'post_date' => '2025-03-04 10:00:00'));
        wp_get_archives(array('type' => 'monthly', 'echo' => 0));
        wp_get_archives(array('type' => 'yearly', 'echo' => 0));
        wp_get_archives(array('type' => 'daily', 'echo' => 0));
        get_calendar(array('display' => false));
        // A theme's author box: get_the_author_posts() in the loop.
        $GLOBALS['post'] = get_post($state['post']);
        setup_postdata($GLOBALS['post']);
        get_the_author_posts();
        wp_reset_postdata();
    },
    'attach' => static function () use (&$state): void {
        // Media Library > Attach: upload.php passes $_REQUEST['found_post_id'] on.
        $upload = wp_upload_dir();
        $path = $upload['path'] . '/typed-attach.png';
        imagepng(imagecreatetruecolor(8, 8), $path);
        $id = wp_insert_attachment(array('post_mime_type' => 'image/png', 'post_title' => 'Typed attach', 'post_status' => 'inherit'), $path, 0);
        $_REQUEST = array('media' => array((string) $id), 'found_post_id' => (string) $state['post']);
        // wp_media_attach_action() ends with wp_redirect() and exit.
        $stop = static function (): void {
            throw new RuntimeException('redirect');
        };
        add_filter('wp_redirect', $stop);
        try {
            wp_media_attach_action($_REQUEST['found_post_id']);
        } catch (RuntimeException $redirect) {
        } finally {
            remove_filter('wp_redirect', $stop);
            $_REQUEST = array();
        }
    },
    'trash-and-delete' => static function () use (&$state, $run): void {
        wp_trash_post($state['post']);
        wp_untrash_post($state['post']);
        // wp_untrash_post() restores a draft; the front-end requests read the post.
        wp_publish_post($state['post']);
        $doomed = wp_insert_post(array('post_title' => 'Doomed', 'post_status' => 'publish'));
        wp_delete_post($doomed, true);
        wp_delete_user($state['user'], get_current_user_id());
        // A user deleted without a new owner takes their posts and links along.
        $owner = wp_insert_user(array('user_login' => 'typed_owner_' . $run, 'user_pass' => 'typed-pass-4', 'user_email' => 'owner-' . $run . '@example.invalid', 'role' => 'author'));
        wp_insert_post(array('post_title' => 'Owned', 'post_status' => 'publish', 'post_author' => $owner));
        wp_insert_link(array('link_name' => 'Owned link', 'link_url' => 'https://example.invalid/owned', 'link_owner' => $owner));
        wp_delete_user($owner);
    },
);

$results = array();
foreach ($steps as $name => $step) {
    try {
        $step();
        $results[$name] = 'ok';
    } catch (Throwable $error) {
        $results[$name] = get_class($error) . ': ' . substr($error->getMessage(), 0, 160);
    }
}
echo wp_json_encode(
    array(
        'steps' => $results,
        'duplicate' => $state['duplicate'] ?? null,
        'post' => $state['post'] ?? null,
        'category' => $state['category'] ?? null,
        'comment' => $state['comment'] ?? null,
        'page' => $state['page'] ?? null,
    ),
    JSON_UNESCAPED_SLASHES
), "\n";
